(* Implements: SCM_INTERP *)
structure ScmInterp :> SCM_INTERP =
struct
  structure C = ScmCore

  datatype real_val =
      RInt of IntInf.int
    | RRat of Rational.t
    | RFlo of real

  datatype value =
      VNull
    | VBool of bool
    | VVoid
    | VEof
    | VChar of int
    | VInt of IntInf.int
    | VRat of Rational.t
    | VFlo of real
    | VComp of real_val * real_val
    | VSym of string
    | VStr of int array * bool
    | VPair of value ref * value ref * bool
    | VVec of value array * bool
    | VBytes of Word8Array.array * bool
    | VBox of value ref
    | VUninit
    | VMulti of value vector
    | VProc of proc_rep
    | VCont of cont_rep
    | VOpaque of exn

  and proc_rep =
      PClosure of {
        id : int,
        uid : int,
        name : string option,
        clauses : (C.arity * int list * C.core_exp) list,
        env : value IntMap.map,
        span : C.span
      }
    | PPrim of int * string

  and cont_rep =
      KReified of {
        uid : int,
        k : value -> outcome,
        winders : winder_frame list,
        handlers : value list,
        params : (int * value) list
      }

  and winder_frame = Winder of {
    id : int,
    beforeFn : value,
    afterFn : value
  }

  and outcome =
      Done of value
    | Uncaught of value
    | StepLimit

  (* Internal opaque carriers for un-converted SetVar slots, LetrecStar slots,
     and interpreter I/O ports *)
  exception EVarSlot of value ref
  exception ERecSlot of int * value ref

  datatype port_dir = PortIn | PortOut
  datatype port_kind =
      PkStdIn
    | PkStdOut
    | PkStdErr
    | PkFileIn of TextIO.instream
    | PkFileOut of TextIO.outstream
    | PkBinFileIn of BinIO.instream
    | PkBinFileOut of BinIO.outstream
    | PkStrIn of {data : string, pos : int ref}
    | PkStrOut of CharBuf.t
  exception EPort of {
    id : int,
    dir : port_dir,
    closed : bool ref,
    peeked : int option ref,
    kind : port_kind
  }

  datatype prim_result =
      PrimVal of value
    | PrimRaise of value

  type tail_entry = {
    name : string,
    span : C.span,
    argc : int
  }

  type debug_hooks = {
    onCall : (string * C.span * value list -> unit) option,
    onReturn : (string * C.span * value -> unit) option,
    onTailCall : (string * C.span * value list -> unit) option,
    onRaise : (value * C.span -> unit) option,
    onStep : (C.core_exp -> unit) option
  }

  type debug_env = value IntMap.map

  type frame_info = {
    name : string,
    span : C.span,
    isTail : bool,
    args : value list,
    paramStamps : int list,
    env : debug_env
  }

  type runtime_hooks = {
    getWinders : unit -> winder_frame list,
    setWinders : winder_frame list -> unit,
    getHandlers : unit -> value list,
    setHandlers : value list -> unit,
    getParams : unit -> (int * value) list,
    setParams : (int * value) list -> unit,
    reifyCont : {
      k : value -> outcome,
      winders : winder_frame list,
      handlers : value list,
      params : (int * value) list
    } -> value,
    invokeCont : value * value -> outcome option,
    liftCont : (value -> outcome) -> value
  }

  type config = {
    steps : int option,
    debug : debug_hooks,
    extraPrims : (string * (value list -> prim_result)) list,
    applyOpaque : (value * value list * (value -> outcome) * C.span -> outcome option) option
  }

  val defaultDebugHooks : debug_hooks = {
    onCall = NONE,
    onReturn = NONE,
    onTailCall = NONE,
    onRaise = NONE,
    onStep = NONE
  }

  val nextUidCounter = ref 1
  fun allocUid () : int =
    let val u = !nextUidCounter in
      nextUidCounter := u + 1;
      u
    end

  fun defaultRuntimeHooks () : runtime_hooks =
    let
      val winders : winder_frame list ref = ref []
      val handlers : value list ref = ref []
      val params : (int * value) list ref = ref []
      fun reify {k, winders = ws, handlers = hs, params = ps} =
        VCont (KReified {uid = allocUid (), k = k, winders = ws, handlers = hs, params = ps})
    in
      {
        getWinders = fn () => !winders,
        setWinders = fn ws => winders := ws,
        getHandlers = fn () => !handlers,
        setHandlers = fn hs => handlers := hs,
        getParams = fn () => !params,
        setParams = fn ps => params := ps,
        reifyCont = reify,
        invokeCont = fn _ => NONE,
        liftCont = fn k => reify {k = k, winders = !winders, handlers = !handlers, params = !params}
      }
    end

  val defaultConfig : config = {
    steps = NONE,
    debug = defaultDebugHooks,
    extraPrims = [],
    applyOpaque = NONE
  }

  val tailRingCap = 64

  type vm = {
    prog : C.program ref,
    globals : value StringTable.table,
    stepLimit : int option,
    hasBudget : bool,
    stepsTaken : int ref,
    debug : debug_hooks ref,
    hasDebug : bool ref,
    frameHook : (frame_info -> (value -> unit) option) option ref,
    stepEnvHook : (C.core_exp * value IntMap.map -> unit) option ref,
    interruptPollHook : (unit -> unit) option ref,
    hasInterruptPoll : bool ref,
    opaqueProcHook : (exn -> bool) option ref,
    hooks : runtime_hooks,
    extraPrims : (value list -> prim_result) StringMap.map,
    applyOpaque : (value * value list * (value -> outcome) * C.span -> outcome option) option,
    tailRing : tail_entry array,
    tailRingPos : int ref,
    tailRingCount : int ref,
    assignedVars : IntSet.set ref,
    curInPort : value ref,
    curOutPort : value ref,
    curErrPort : value ref,
    transcript : TextIO.outstream option ref
  }

  fun debugEnabled (d : debug_hooks) : bool =
    Option.isSome (#onCall d)
    orelse Option.isSome (#onReturn d)
    orelse Option.isSome (#onTailCall d)
    orelse Option.isSome (#onStep d)

  fun refreshHasDebug (vm : vm) : unit =
    #hasDebug vm :=
      (debugEnabled (!(#debug vm))
       orelse Option.isSome (!(#frameHook vm))
       orelse Option.isSome (!(#stepEnvHook vm)))

  fun exnHasConstructor (ex : exn, ctor : string) : bool =
    let val nm = General.exnName ex in
      nm = ctor orelse String.isSuffix ("." ^ ctor) nm
    end

  fun isOpaqueProcedure (vm : vm, ex : exn) : bool =
    case !(#opaqueProcHook vm) of
      SOME pred => pred ex
    | NONE =>
        Option.isSome (#applyOpaque vm)
        andalso exnHasConstructor (ex, "EInterpEvalProc")

  fun globalKey (lib : C.lib_ref, slot : int) : string =
    C.libRefToString lib ^ "#" ^ Int.toString slot

  (* ---- Numeric tower helpers ---- *)

  fun normalizeRat (r : Rational.t) : value =
    if Rational.isInt r then VInt (Rational.num r)
    else VRat r

  fun realValZero (RInt z) = z = 0
    | realValZero (RRat r) = Rational.isZero r
    | realValZero (RFlo _) = false

  fun normalizeRealVal (RInt z) = RInt z
    | normalizeRealVal (RRat r) =
        if Rational.isInt r then RInt (Rational.num r) else RRat r
    | normalizeRealVal (RFlo r) = RFlo r

  fun realValToValue (RInt z) = VInt z
    | realValToValue (RRat r) = normalizeRat r
    | realValToValue (RFlo r) = VFlo r

  fun makeComp (re : real_val, im : real_val) : value =
    let
      val re' = normalizeRealVal re
      val im' = normalizeRealVal im
    in
      if realValZero im' then realValToValue re'
      else VComp (re', im')
    end

  fun realValToReal (RInt z) = Real.fromLargeInt z
    | realValToReal (RRat r) = Rational.toReal r
    | realValToReal (RFlo r) = r

  fun realValIsExact (RFlo _) = false
    | realValIsExact _ = true

  fun realValToInexact (RFlo r) = RFlo r
    | realValToInexact rv = RFlo (realValToReal rv)

  fun realValToRat (RInt z) = Rational.fromIntInf z
    | realValToRat (RRat r) = r
    | realValToRat (RFlo r) =
        case Rational.fromRealExact r of
          SOME q => q
        | NONE => raise Domain

  fun addRV (a : real_val, b : real_val) : real_val =
    case (a, b) of
      (RInt x, RInt y) => RInt (x + y)
    | (RFlo x, _) => RFlo (x + realValToReal b)
    | (_, RFlo y) => RFlo (realValToReal a + y)
    | _ => normalizeRealVal (RRat (Rational.+ (realValToRat a, realValToRat b)))

  fun subRV (a : real_val, b : real_val) : real_val =
    case (a, b) of
      (RInt x, RInt y) => RInt (x - y)
    | (RFlo x, _) => RFlo (x - realValToReal b)
    | (_, RFlo y) => RFlo (realValToReal a - y)
    | _ => normalizeRealVal (RRat (Rational.- (realValToRat a, realValToRat b)))

  fun mulRV (a : real_val, b : real_val) : real_val =
    case (a, b) of
      (RInt x, RInt y) => RInt (x * y)
    | (RFlo x, _) => RFlo (x * realValToReal b)
    | (_, RFlo y) => RFlo (realValToReal a * y)
    | _ => normalizeRealVal (RRat (Rational.* (realValToRat a, realValToRat b)))

  fun negRV (RInt x) = RInt (IntInf.~ x)
    | negRV (RRat r) = RRat (Rational.~ r)
    | negRV (RFlo f) = RFlo (~ f)

  fun divRV (a : real_val, b : real_val) : real_val =
    case (a, b) of
      (RFlo x, _) => RFlo (x / realValToReal b)
    | (_, RFlo y) => RFlo (realValToReal a / y)
    | _ =>
        let val rb = realValToRat b in
          if Rational.isZero rb then raise Div
          else normalizeRealVal (RRat (Rational./ (realValToRat a, rb)))
        end

  fun eqRV (a : real_val, b : real_val) : bool =
    case (a, b) of
      (RInt x, RInt y) => x = y
    | (RRat x, RRat y) => x = y
    | (RInt x, RRat y) => Rational.fromIntInf x = y
    | (RRat x, RInt y) => x = Rational.fromIntInf y
    | (RFlo x, RFlo y) => Real.== (x, y)
    | (RFlo x, _) =>
        if not (Real.isFinite x) then false
        else (case Rational.fromRealExact x of SOME rx => rx = realValToRat b | NONE => false)
    | (_, RFlo y) =>
        if not (Real.isFinite y) then false
        else (case Rational.fromRealExact y of SOME ry => realValToRat a = ry | NONE => false)

  fun cmpRV (a : real_val, b : real_val) : order =
    case (a, b) of
      (RInt x, RInt y) => IntInf.compare (x, y)
    | (RRat x, RRat y) => Rational.compare (x, y)
    | (RInt x, RRat y) => Rational.compare (Rational.fromIntInf x, y)
    | (RRat x, RInt y) => Rational.compare (x, Rational.fromIntInf y)
    | (RFlo x, RFlo y) => Real.compare (x, y)
    | (RFlo x, _) =>
        if Real.isNan x then raise IEEEReal.Unordered
        else if not (Real.isFinite x) then if Real.signBit x then LESS else GREATER
        else (case Rational.fromRealExact x of
                SOME rx => Rational.compare (rx, realValToRat b)
              | NONE => Real.compare (x, realValToReal b))
    | (_, RFlo y) =>
        if Real.isNan y then raise IEEEReal.Unordered
        else if not (Real.isFinite y) then if Real.signBit y then GREATER else LESS
        else (case Rational.fromRealExact y of
                SOME ry => Rational.compare (realValToRat a, ry)
              | NONE => Real.compare (realValToReal a, y))

  fun valueToComp (VInt z) = SOME (RInt z, RInt 0)
    | valueToComp (VRat r) = SOME (RRat r, RInt 0)
    | valueToComp (VFlo f) = SOME (RFlo f, RInt 0)
    | valueToComp (VComp (re, im)) = SOME (re, im)
    | valueToComp _ = NONE

  fun valueToRealVal (VInt z) = SOME (RInt z)
    | valueToRealVal (VRat r) = SOME (RRat r)
    | valueToRealVal (VFlo f) = SOME (RFlo f)
    | valueToRealVal (VComp (re, im)) =
        if realValZero im then SOME re else NONE
    | valueToRealVal _ = NONE

  (* ---- Constant datum materialization ---- *)

  fun constToRealVal (C.CInt z) = RInt z
    | constToRealVal (C.CRat (p, q)) = normalizeRealVal (RRat (Rational.make (p, q)))
    | constToRealVal (C.CFlo f) = RFlo f
    | constToRealVal _ = RInt 0

  fun constToValue (d : C.const_datum) : value =
    case d of
      C.CNull => VNull
    | C.CBool b => VBool b
    | C.CVoid => VVoid
    | C.CEof => VEof
    | C.CChar c => VChar c
    | C.CSym s => VSym s
    | C.CStr s => VStr (Array.fromList (Utf8.explode s), false)
    | C.CBytes bv =>
        let
          val n = Word8Vector.length bv
          val arr = Word8Array.tabulate (n, fn i => Word8Vector.sub (bv, i))
        in
          VBytes (arr, false)
        end
    | C.CInt z => VInt z
    | C.CRat (p, q) => normalizeRat (Rational.make (p, q))
    | C.CFlo f => VFlo f
    | C.CComp (re, im) => makeComp (constToRealVal re, constToRealVal im)
    | C.CPair (a, b) => VPair (ref (constToValue a), ref (constToValue b), false)
    | C.CVec v => VVec (Array.tabulate (Vector.length v, fn i => constToValue (Vector.sub (v, i))), false)
    | C.CGraph {root, nodes} =>
        let
          val n = Vector.length nodes
          val slots = Array.array (n, VNull)
          val () =
            Vector.appi (fn (i, gn) =>
              case gn of
                C.GAtom atom => Array.update (slots, i, constToValue atom)
              | C.GPair _ => Array.update (slots, i, VPair (ref VNull, ref VNull, false))
              | C.GVec v => Array.update (slots, i, VVec (Array.array (Vector.length v, VNull), false))
            ) nodes
          val () =
            Vector.appi (fn (i, gn) =>
              case gn of
                C.GAtom _ => ()
              | C.GPair (a, b) =>
                  (case Array.sub (slots, i) of
                     VPair (ca, cd, _) => (ca := Array.sub (slots, a); cd := Array.sub (slots, b))
                   | _ => ())
              | C.GVec v =>
                  (case Array.sub (slots, i) of
                     VVec (arr, _) =>
                       Vector.appi (fn (k, idx) => Array.update (arr, k, Array.sub (slots, idx))) v
                   | _ => ())
            ) nodes
        in
          Array.sub (slots, root)
        end

  (* ---- Equality (`eq?`, `eqv?`, cycle-safe `equal?`) ---- *)

  fun eqVal (a : value, b : value) : bool =
    case (a, b) of
      (VNull, VNull) => true
    | (VBool x, VBool y) => x = y
    | (VVoid, VVoid) => true
    | (VEof, VEof) => true
    | (VChar x, VChar y) => x = y
    | (VSym x, VSym y) => x = y
    | (VInt x, VInt y) => x = y
    | (VPair (r1, _, _), VPair (r2, _, _)) => r1 = r2
    | (VStr (a1, _), VStr (a2, _)) => a1 = a2
    | (VVec (a1, _), VVec (a2, _)) => a1 = a2
    | (VBytes (a1, _), VBytes (a2, _)) => a1 = a2
    | (VBox r1, VBox r2) => r1 = r2
    | (VProc (PClosure c1), VProc (PClosure c2)) => #uid c1 = #uid c2
    | (VProc (PPrim (u1, _)), VProc (PPrim (u2, _))) => u1 = u2
    | (VCont (KReified k1), VCont (KReified k2)) => #uid k1 = #uid k2
    | (VOpaque (EPort p1), VOpaque (EPort p2)) => #id p1 = #id p2
    | (VUninit, VUninit) => true
    | _ => false

  fun eqvRV (a : real_val, b : real_val) : bool =
    case (a, b) of
      (RInt x, RInt y) => x = y
    | (RRat x, RRat y) => x = y
    | (RInt x, RRat y) => Rational.fromIntInf x = y
    | (RRat x, RInt y) => x = Rational.fromIntInf y
    | (RFlo x, RFlo y) =>
        if Real.isNan x andalso Real.isNan y then true
        else if Real.== (x, 0.0) andalso Real.== (y, 0.0) then Real.signBit x = Real.signBit y
        else Real.== (x, y)
    | _ => false

  fun eqvVal (a : value, b : value) : bool =
    case (a, b) of
      (VInt x, VInt y) => x = y
    | (VRat x, VRat y) => x = y
    | (VFlo x, VFlo y) => eqvRV (RFlo x, RFlo y)
    | (VComp (r1, i1), VComp (r2, i2)) => eqvRV (r1, r2) andalso eqvRV (i1, i2)
    | _ => eqVal (a, b)

  fun strEq (a : int array, b : int array) : bool =
    let
      val n = Array.length a
      fun loop i =
        if i >= n then true
        else if Array.sub (a, i) = Array.sub (b, i) then loop (i + 1)
        else false
    in
      n = Array.length b andalso loop 0
    end

  fun bytesEq (a : Word8Array.array, b : Word8Array.array) : bool =
    let
      val n = Word8Array.length a
      fun loop i =
        if i >= n then true
        else if Word8Array.sub (a, i) = Word8Array.sub (b, i) then loop (i + 1)
        else false
    in
      n = Word8Array.length b andalso loop 0
    end

  fun valueEq (a0 : value, b0 : value) : bool =
    let
      fun fast (a, b, depth) : bool option =
        if eqvVal (a, b) then SOME true
        else if depth <= 0 then NONE
        else
          case (a, b) of
            (VPair (ca1, cd1, _), VPair (ca2, cd2, _)) =>
              (case fast (!ca1, !ca2, depth - 1) of
                 SOME true => fast (!cd1, !cd2, depth - 1)
               | res => res)
          | (VVec (v1, _), VVec (v2, _)) =>
              let
                val n = Array.length v1
                fun loop i =
                  if i >= n then SOME true
                  else
                    case fast (Array.sub (v1, i), Array.sub (v2, i), depth - 1) of
                      SOME true => loop (i + 1)
                    | res => res
              in
                if n <> Array.length v2 then SOME false else loop 0
              end
          | (VStr (s1, _), VStr (s2, _)) => SOME (strEq (s1, s2))
          | (VBytes (b1, _), VBytes (b2, _)) => SOME (bytesEq (b1, b2))
          | _ => SOME false

      fun slow (a, b, seen : (value * value) list) : bool * (value * value) list =
        if eqvVal (a, b) then (true, seen)
        else if List.exists (fn (x, y) => eqVal (x, a) andalso eqVal (y, b)) seen then (true, seen)
        else
          case (a, b) of
            (VPair (ca1, cd1, _), VPair (ca2, cd2, _)) =>
              let
                val seen1 = (a, b) :: seen
                val (ok1, seen2) = slow (!ca1, !ca2, seen1)
              in
                if not ok1 then (false, seen2)
                else slow (!cd1, !cd2, seen2)
              end
          | (VVec (v1, _), VVec (v2, _)) =>
              let
                val n = Array.length v1
                fun loop (i, s) =
                  if i >= n then (true, s)
                  else
                    let val (ok, s') = slow (Array.sub (v1, i), Array.sub (v2, i), s) in
                      if not ok then (false, s') else loop (i + 1, s')
                    end
              in
                if n <> Array.length v2 then (false, seen)
                else loop (0, (a, b) :: seen)
              end
          | (VStr (s1, _), VStr (s2, _)) => (strEq (s1, s2), seen)
          | (VBytes (b1, _), VBytes (b2, _)) => (bytesEq (b1, b2), seen)
          | _ => (false, seen)
    in
      case fast (a0, b0, 64) of
        SOME res => res
      | NONE => #1 (slow (a0, b0, []))
    end

  (* ---- Cycle-safe value formatter ---- *)

  fun fmtInt (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun fmtIntInf (z : IntInf.int) : string =
    if z < 0 then "-" ^ IntInf.toString (IntInf.~ z) else IntInf.toString z

  fun fmtFlo (r : real) : string =
    if Real.isNan r then
      if Real.signBit r then "-nan.0" else "+nan.0"
    else if not (Real.isFinite r) then
      if Real.signBit r then "-inf.0" else "+inf.0"
    else if Real.== (r, 0.0) then
      if Real.signBit r then "-0.0" else "0.0"
    else
      let
        val {class, sign, digits, exp} = Real.toDecimal r
        val sgn = if sign then "-" else ""
        fun zeros k = if k <= 0 then "" else String.implode (List.tabulate (k, fn _ => #"0"))
        fun dsStr ds = String.implode (List.map (fn d => Char.chr (48 + d)) ds)
      in
        case class of
          IEEEReal.ZERO => sgn ^ "0.0"
        | _ =>
            (case digits of
               [] => sgn ^ "0.0"
             | d0 :: rest =>
                 let val len = List.length digits in
                   if exp >= 1 andalso exp <= 15 then
                     if len <= exp then sgn ^ dsStr digits ^ zeros (exp - len) ^ ".0"
                     else sgn ^ dsStr (List.take (digits, exp)) ^ "." ^ dsStr (List.drop (digits, exp))
                   else if exp >= ~3 andalso exp <= 0 then
                     sgn ^ "0." ^ zeros (~exp) ^ dsStr digits
                   else
                     sgn ^ String.str (Char.chr (48 + d0)) ^ "."
                     ^ (if List.null rest then "0" else dsStr rest)
                     ^ "e" ^ fmtInt (exp - 1)
                 end)
      end

  fun fmtRV (RInt z) = fmtIntInf z
    | fmtRV (RRat q) = fmtIntInf (Rational.num q) ^ "/" ^ fmtIntInf (Rational.den q)
    | fmtRV (RFlo f) = fmtFlo f

  fun fmtRVImag (rv : real_val) : string =
    case rv of
      RInt z => if z >= 0 then "+" ^ fmtIntInf z ^ "i" else fmtIntInf z ^ "i"
    | RRat q =>
        let val s = fmtRV (RRat q) in
          if Rational.sign q >= 0 then "+" ^ s ^ "i" else s ^ "i"
        end
    | RFlo f =>
        if Real.isNan f orelse not (Real.isFinite f) then
          let val s = fmtFlo f in
            if String.sub (s, 0) = #"+" orelse String.sub (s, 0) = #"-" then s ^ "i"
            else "+" ^ s ^ "i"
          end
        else if Real.signBit f then fmtFlo f ^ "i"
        else "+" ^ fmtFlo f ^ "i"

  fun valueToString (v0 : value) : string =
    let
      fun go (v : value, visited : value list) : string =
        case v of
          VNull => "()"
        | VBool true => "#t"
        | VBool false => "#f"
        | VVoid => "#<void>"
        | VEof => "#<eof>"
        | VChar c => "#\\x" ^ Int.fmt StringCvt.HEX c
        | VInt z => fmtIntInf z
        | VRat q => fmtIntInf (Rational.num q) ^ "/" ^ fmtIntInf (Rational.den q)
        | VFlo f => fmtFlo f
        | VComp (re, im) => fmtRV re ^ fmtRVImag im
        | VSym s => s
        | VStr (arr, _) =>
            let
              val codes = Array.foldr op:: [] arr
              val raw = Utf8.implode codes
            in
              "\"" ^ String.toString raw ^ "\""
            end
        | VBytes (arr, _) =>
            let
              val n = Word8Array.length arr
              val xs = List.tabulate (n, fn i => Int.toString (Word8.toInt (Word8Array.sub (arr, i))))
            in
              "#u8(" ^ String.concatWith " " xs ^ ")"
            end
        | VBox r => "#<box " ^ go (!r, v :: visited) ^ ">"
        | VUninit => "#<uninitialized>"
        | VMulti vec =>
            let val xs = Vector.foldr (fn (x, acc) => go (x, visited) :: acc) [] vec in
              "#<values " ^ String.concatWith " " xs ^ ">"
            end
        | VProc (PClosure {name = SOME nm, ...}) => "#<procedure:" ^ nm ^ ">"
        | VProc (PClosure {name = NONE, ...}) => "#<procedure>"
        | VProc (PPrim (_, nm)) => "#<prim:" ^ nm ^ ">"
        | VCont _ => "#<continuation>"
        | VOpaque (EPort {dir = PortIn, ...}) => "#<input-port>"
        | VOpaque (EPort {dir = PortOut, ...}) => "#<output-port>"
        | VOpaque _ => "#<opaque>"
        | VPair _ =>
            if List.exists (fn x => eqVal (x, v)) visited then "#<cycle>"
            else
              let
                val vis' = v :: visited
                fun walkPair (cur, acc) =
                  case cur of
                    VNull => "(" ^ String.concatWith " " (List.rev acc) ^ ")"
                  | VPair (ca, cd, _) =>
                      let
                        val aStr = go (!ca, vis')
                        val next = !cd
                      in
                        if List.exists (fn x => eqVal (x, next)) vis' then
                          "(" ^ String.concatWith " " (List.rev (aStr :: acc)) ^ " . #<cycle>)"
                        else
                          walkPair (next, aStr :: acc)
                      end
                  | _ =>
                      "(" ^ String.concatWith " " (List.rev acc) ^ " . " ^ go (cur, vis') ^ ")"
              in
                walkPair (v, [])
              end
        | VVec (arr, _) =>
            if List.exists (fn x => eqVal (x, v)) visited then "#<cycle>"
            else
              let
                val vis' = v :: visited
                val xs = Array.foldr (fn (x, acc) => go (x, vis') :: acc) [] arr
              in
                "#(" ^ String.concatWith " " xs ^ ")"
              end
    in
      go (v0, [])
    end

  (* ---- Scheme numeric parsing, formatting, and port I/O ---- *)

  val negZero : real = Real.copySign (0.0, ~1.0)
  val nanVal : real = Real.posInf - Real.posInf

  fun asciiLower (c : char) : char =
    let val n = Char.ord c in
      if n >= 65 andalso n <= 90 then Char.chr (n + 32) else c
    end

  fun asciiLowerStr (s : string) : string = String.map asciiLower s

  fun digitVal (r : int, c : char) : int option =
    let val n = Char.ord c in
      if n >= 48 andalso n <= 57 then
        let val d = n - 48 in if d < r then SOME d else NONE end
      else if r = 16 andalso n >= 65 andalso n <= 70 then SOME (n - 55)
      else if r = 16 andalso n >= 97 andalso n <= 102 then SOME (n - 87)
      else NONE
    end

  fun parseDigits (r : int, s : string) : IntInf.int option =
    if String.size s = 0 then NONE
    else
      let
        val br = IntInf.fromInt r
        fun loop (i, acc) =
          if i >= String.size s then SOME acc
          else
            case digitVal (r, String.sub (s, i)) of
              NONE => NONE
            | SOME d => loop (i + 1, acc * br + IntInf.fromInt d)
      in
        loop (0, 0)
      end

  fun decimalStrToReal (s : string) : real option =
    let
      val low = asciiLowerStr s
      val sml = String.map (fn #"-" => #"~" | c => c) low
    in
      Real.fromString sml
    end

  fun parseRealPart (s : string, radix : int, forceExact : bool option) : real_val option =
    let
      val low = asciiLowerStr s
    in
      if low = "+inf.0" then
        if forceExact = SOME true then NONE else SOME (RFlo Real.posInf)
      else if low = "-inf.0" then
        if forceExact = SOME true then NONE else SOME (RFlo Real.negInf)
      else if low = "+nan.0" then
        if forceExact = SOME true then NONE else SOME (RFlo nanVal)
      else if low = "-nan.0" then
        if forceExact = SOME true then NONE else SOME (RFlo (Real.copySign (nanVal, ~1.0)))
      else
        let
          val n = String.size low
          val (isNeg, body) =
            if n > 0 andalso String.sub (low, 0) = #"+" then (false, String.extract (low, 1, NONE))
            else if n > 0 andalso String.sub (low, 0) = #"-" then (true, String.extract (low, 1, NONE))
            else (false, low)
          fun applySign z = if isNeg then IntInf.~ z else z
          fun coerceExact rv =
            case forceExact of
              NONE => SOME rv
            | SOME true =>
                (SOME (normalizeRealVal (RRat (realValToRat rv))) handle Domain => NONE)
            | SOME false => SOME (RFlo (realValToReal rv))
        in
          case String.fields (fn c => c = #"/") body of
            [numStr, denStr] =>
              (case (parseDigits (radix, numStr), parseDigits (radix, denStr)) of
                 (SOME nv, SOME dv) =>
                   if dv = 0 then NONE
                   else coerceExact (normalizeRealVal (RRat (Rational.make (applySign nv, dv))))
               | _ => NONE)
          | [single] =>
              (case parseDigits (radix, single) of
                 SOME iv => coerceExact (RInt (applySign iv))
               | NONE =>
                   if radix <> 10 then NONE
                   else
                     let
                       val normalized =
                         String.map (fn #"s" => #"e" | #"f" => #"e" | #"d" => #"e" | #"l" => #"e" | c => c) single
                       val hasDot = CharVector.exists (fn c => c = #".") normalized
                       val hasExp = CharVector.exists (fn c => c = #"e") normalized
                     in
                       if not hasDot andalso not hasExp then NONE
                       else
                         let
                           val decText = (if isNeg then "-" else "") ^ normalized
                         in
                           case forceExact of
                             SOME true =>
                               let
                                 val (mantStr, expVal) =
                                   case String.fields (fn c => c = #"e") normalized of
                                     [m] => (m, 0)
                                   | [m, es] =>
                                       let
                                         val (eNeg, eBody) =
                                           if String.size es > 0 andalso String.sub (es, 0) = #"-" then
                                             (true, String.extract (es, 1, NONE))
                                           else if String.size es > 0 andalso String.sub (es, 0) = #"+" then
                                             (false, String.extract (es, 1, NONE))
                                           else (false, es)
                                       in
                                         case parseDigits (10, eBody) of
                                           SOME ez =>
                                             let val ei = IntInf.toInt ez handle Overflow => 1000000 in
                                               (m, if eNeg then ~ei else ei)
                                             end
                                         | NONE => ("", 0)
                                       end
                                   | _ => ("", 0)
                                 fun pow10 k =
                                   let
                                     fun go (0, acc) = acc
                                       | go (m, acc) = go (m - 1, acc * IntInf.fromInt 10)
                                   in
                                     go (k, IntInf.fromInt 1)
                                   end
                               in
                                 case String.fields (fn c => c = #".") mantStr of
                                   [ip, fp] =>
                                     if ip = "" andalso fp = "" then NONE
                                     else
                                       (case (if ip = "" then SOME (IntInf.fromInt 0) else parseDigits (10, ip),
                                              if fp = "" then SOME (IntInf.fromInt 0) else parseDigits (10, fp)) of
                                          (SOME _, SOME _) =>
                                            let
                                              val allDigits = ip ^ fp
                                              val totalExp = expVal - String.size fp
                                            in
                                              case parseDigits (10, allDigits) of
                                                NONE => NONE
                                              | SOME mant =>
                                                  let val smant = applySign mant in
                                                    if Int.abs totalExp > 10000 then NONE
                                                    else if totalExp >= 0 then
                                                      SOME (RInt (smant * pow10 totalExp))
                                                    else
                                                      SOME (normalizeRealVal (RRat (Rational.make (smant, pow10 (~totalExp)))))
                                                  end
                                            end
                                        | _ => NONE)
                                 | [ip] =>
                                     (case parseDigits (10, ip) of
                                        NONE => NONE
                                      | SOME mant =>
                                          if Int.abs expVal > 10000 then NONE
                                          else
                                            let val smant = applySign mant in
                                              if expVal >= 0 then
                                                SOME (RInt (smant * pow10 expVal))
                                              else
                                                SOME (normalizeRealVal (RRat (Rational.make (smant, pow10 (~expVal)))))
                                            end)
                                 | _ => NONE
                               end
                           | _ =>
                               (case decimalStrToReal decText of
                                  SOME f => SOME (RFlo (if isNeg andalso Real.== (f, 0.0) then negZero else f))
                                | NONE => NONE)
                         end
                     end)
          | _ => NONE
        end
    end

  fun splitNumberPrefix (s : string, radix0 : int) : (int * bool option * string) option =
    let
      fun loop (i, radOpt : int option, exOpt : bool option) =
        if i + 1 < String.size s andalso String.sub (s, i) = #"#" then
          case asciiLower (String.sub (s, i + 1)) of
            #"b" => if Option.isSome radOpt then NONE else loop (i + 2, SOME 2, exOpt)
          | #"o" => if Option.isSome radOpt then NONE else loop (i + 2, SOME 8, exOpt)
          | #"d" => if Option.isSome radOpt then NONE else loop (i + 2, SOME 10, exOpt)
          | #"x" => if Option.isSome radOpt then NONE else loop (i + 2, SOME 16, exOpt)
          | #"e" => if Option.isSome exOpt then NONE else loop (i + 2, radOpt, SOME true)
          | #"i" => if Option.isSome exOpt then NONE else loop (i + 2, radOpt, SOME false)
          | _ => NONE
        else
          SOME (Option.getOpt (radOpt, radix0), exOpt, String.extract (s, i, NONE))
    in
      loop (0, NONE, NONE)
    end

  fun parseSchemeNumber (raw : string, radix0 : int) : value option =
    if radix0 <> 2 andalso radix0 <> 8 andalso radix0 <> 10 andalso radix0 <> 16 then NONE
    else
      case splitNumberPrefix (raw, radix0) of
        NONE => NONE
      | SOME (_, _, "") => NONE
      | SOME (radix, exOpt, body) =>
          let
            val low = asciiLowerStr body
            val n = String.size low
          in
            case String.fields (fn c => c = #"@") low of
              [magS, angS] =>
                (case (parseRealPart (magS, radix, exOpt), parseRealPart (angS, radix, exOpt)) of
                   (SOME rm, SOME ra) =>
                     if realValZero ra then SOME (realValToValue rm)
                     else
                       let
                         val z = Complex.polar (realValToReal rm, realValToReal ra)
                         val res = makeComp (RFlo (#re z), RFlo (#im z))
                       in
                         if exOpt = SOME true then
                           (case valueToComp res of
                              SOME (re, im) =>
                                (SOME (makeComp (RRat (realValToRat re), RRat (realValToRat im)))
                                 handle Domain => NONE)
                            | NONE => SOME res)
                         else SOME res
                       end
                 | _ => NONE)
            | [_] =>
                if String.sub (low, n - 1) = #"i" then
                  let
                    val withoutI = String.substring (low, 0, n - 1)
                    fun findSplit idx =
                      if idx <= 0 then NONE
                      else
                        let val c = String.sub (withoutI, idx) in
                          if (c = #"+" orelse c = #"-")
                             andalso (idx = 0 orelse asciiLower (String.sub (withoutI, idx - 1)) <> #"e")
                             andalso (idx = 0 orelse String.sub (withoutI, idx - 1) <> #"@") then
                            SOME idx
                          else
                            findSplit (idx - 1)
                        end
                    fun parseImagUnit (s : string) : real_val option =
                      if s = "+" orelse s = "" then
                        SOME (if exOpt = SOME false then RFlo 1.0 else RInt 1)
                      else if s = "-" then
                        SOME (if exOpt = SOME false then RFlo ~1.0 else RInt ~1)
                      else
                        parseRealPart (s, radix, exOpt)
                  in
                    case findSplit (String.size withoutI - 1) of
                      NONE =>
                        (case parseImagUnit withoutI of
                           SOME im => SOME (makeComp (if exOpt = SOME false then RFlo 0.0 else RInt 0, im))
                         | NONE => NONE)
                    | SOME sp =>
                        let
                          val reStr = String.substring (withoutI, 0, sp)
                          val imStr = String.extract (withoutI, sp, NONE)
                        in
                          case (parseRealPart (reStr, radix, exOpt), parseImagUnit imStr) of
                            (SOME re, SOME im) =>
                              let
                                val re' = if exOpt = SOME false orelse not (realValIsExact im) then realValToInexact re else re
                                val im' = if exOpt = SOME false orelse not (realValIsExact re) then realValToInexact im else im
                              in
                                SOME (makeComp (re', im'))
                              end
                          | _ => NONE
                        end
                  end
                else
                  (case parseRealPart (low, radix, exOpt) of
                     SOME rv => SOME (realValToValue rv)
                   | NONE => NONE)
            | _ => NONE
          end

  fun fmtRVRadix (rv : real_val, rfOpt : StringCvt.radix option) : string =
    case (rv, rfOpt) of
      (RInt z, SOME rf) =>
        let val s = IntInf.fmt rf (IntInf.abs z) in
          (if z < 0 then "-" else "") ^ String.map Char.toLower s
        end
    | (RRat q, SOME rf) =>
        let
          val ns = IntInf.fmt rf (IntInf.abs (Rational.num q))
          val ds = IntInf.fmt rf (Rational.den q)
        in
          (if Rational.sign q < 0 then "-" else "")
          ^ String.map Char.toLower ns ^ "/" ^ String.map Char.toLower ds
        end
    | (_, NONE) => fmtRV rv
    | (RFlo f, _) => fmtFlo f

  datatype fmt_num_res = FmtOk of string | FmtErr of string

  fun numberToStringVal (v : value, radix : int) : fmt_num_res =
    let
      val rfOpt =
        if radix = 10 then NONE
        else if radix = 2 then SOME StringCvt.BIN
        else if radix = 8 then SOME StringCvt.OCT
        else if radix = 16 then SOME StringCvt.HEX
        else raise Domain
    in
      case valueToComp v of
        NONE => FmtErr "expected number"
      | SOME (re, im) =>
          if Option.isSome rfOpt andalso (not (realValIsExact re) orelse not (realValIsExact im)) then
            FmtErr "non-decimal radix requires exact number"
          else if realValZero im then
            FmtOk (fmtRVRadix (re, rfOpt))
          else
            let
              val reStr = fmtRVRadix (re, rfOpt)
              val imStr = fmtRVRadix (im, rfOpt)
              val needsPlus =
                String.size imStr > 0
                andalso String.sub (imStr, 0) <> #"+"
                andalso String.sub (imStr, 0) <> #"-"
            in
              FmtOk (reStr ^ (if needsPlus then "+" else "") ^ imStr ^ "i")
            end
    end handle Domain => FmtErr "invalid radix (must be 2, 8, 10, or 16)"

  datatype write_mode = ModeWrite | ModeWriteShared | ModeWriteSimple | ModeDisplay

  fun formatCharWrite (c : int) : string =
    case c of
      32 => "#\\space"
    | 10 => "#\\newline"
    | 9 => "#\\tab"
    | 13 => "#\\return"
    | 0 => "#\\null"
    | 7 => "#\\alarm"
    | 8 => "#\\backspace"
    | 27 => "#\\escape"
    | 127 => "#\\delete"
    | _ =>
        if c >= 33 andalso c <= 126 then "#\\" ^ String.str (Char.chr c)
        else "#\\x" ^ String.map Char.toLower (Int.fmt StringCvt.HEX c)

  fun formatStrWrite (arr : int array) : string =
    let
      val buf = CharBuf.new (Array.length arr + 4)
      fun pushOne c =
        case c of
          34 => CharBuf.pushString (buf, "\\\"")
        | 92 => CharBuf.pushString (buf, "\\\\")
        | 10 => CharBuf.pushString (buf, "\\n")
        | 13 => CharBuf.pushString (buf, "\\r")
        | 9 => CharBuf.pushString (buf, "\\t")
        | 7 => CharBuf.pushString (buf, "\\a")
        | 8 => CharBuf.pushString (buf, "\\b")
        | _ =>
            if c < 32 orelse c = 127 then
              CharBuf.pushString (buf, "\\x" ^ String.map Char.toLower (Int.fmt StringCvt.HEX c) ^ ";")
            else
              CharBuf.pushString (buf, Utf8.encode c)
    in
      CharBuf.pushChar (buf, #"\"");
      Array.app pushOne arr;
      CharBuf.pushChar (buf, #"\"");
      CharBuf.contents buf
    end

  fun formatSchemeValue (mode : write_mode, v0 : value) : string =
    let
      fun isCompound (VPair _) = true
        | isCompound (VVec _) = true
        | isCompound _ = false

      val useCycles = (mode <> ModeWriteSimple)
      val shareAll = (mode = ModeWriteShared)
      val active : value list ref = ref []
      val visited : value list ref = ref []
      val shared : (value * int) list ref = ref []
      val nextLbl = ref 0

      fun findShared (v : value) : int option =
        let
          fun loop [] = NONE
            | loop ((x, id) :: rest) = if eqVal (x, v) then SOME id else loop rest
        in
          loop (!shared)
        end

      fun markShared (v : value) : unit =
        case findShared v of
          SOME _ => ()
        | NONE =>
            let val id = !nextLbl in
              nextLbl := id + 1;
              shared := (v, id) :: !shared
            end

      fun scan (v : value) : unit =
        if not (isCompound v) then ()
        else if List.exists (fn x => eqVal (x, v)) (!active) then markShared v
        else if List.exists (fn x => eqVal (x, v)) (!visited) then
          (if shareAll then markShared v else ())
        else (
          visited := v :: !visited;
          active := v :: !active;
          (case v of
             VPair (ca, cd, _) => (scan (!ca); scan (!cd))
           | VVec (arr, _) => Array.app scan arr
           | _ => ());
          active := (case !active of _ :: rest => rest | [] => [])
        )

      val () = if useCycles then scan v0 else ()
      val emitted : value list ref = ref []

      fun go (v : value, depth : int) : string =
        if depth > 2000 andalso not useCycles then "#<cycle>"
        else
          case v of
            VNull => "()"
          | VBool true => "#t"
          | VBool false => "#f"
          | VVoid => "#<void>"
          | VEof => "#<eof>"
          | VChar c => if mode = ModeDisplay then Utf8.encode c else formatCharWrite c
          | VInt _ => (case numberToStringVal (v, 10) of FmtOk s => s | FmtErr _ => "0")
          | VRat _ => (case numberToStringVal (v, 10) of FmtOk s => s | FmtErr _ => "0")
          | VFlo _ => (case numberToStringVal (v, 10) of FmtOk s => s | FmtErr _ => "0.0")
          | VComp _ => (case numberToStringVal (v, 10) of FmtOk s => s | FmtErr _ => "0+0i")
          | VSym s => s
          | VStr (arr, _) =>
              if mode = ModeDisplay then Utf8.implode (Array.foldr op:: [] arr)
              else formatStrWrite arr
          | VBytes (arr, _) =>
              let
                val n = Word8Array.length arr
                val xs = List.tabulate (n, fn i => Int.toString (Word8.toInt (Word8Array.sub (arr, i))))
              in
                "#u8(" ^ String.concatWith " " xs ^ ")"
              end
          | VBox r => "#<box " ^ go (!r, depth + 1) ^ ">"
          | VUninit => "#<uninitialized>"
          | VMulti vec =>
              let val xs = Vector.foldr (fn (x, acc) => go (x, depth + 1) :: acc) [] vec in
                "#<values " ^ String.concatWith " " xs ^ ">"
              end
          | VProc (PClosure {name = SOME nm, ...}) => "#<procedure:" ^ nm ^ ">"
          | VProc (PClosure {name = NONE, ...}) => "#<procedure>"
          | VProc (PPrim (_, nm)) => "#<prim:" ^ nm ^ ">"
          | VCont _ => "#<continuation>"
          | VOpaque (EPort {dir = PortIn, ...}) => "#<input-port>"
          | VOpaque (EPort {dir = PortOut, ...}) => "#<output-port>"
          | VOpaque _ => "#<opaque>"
          | VPair _ =>
              let
                fun emitBody () =
                  let
                    fun walk (cur, acc) =
                      case cur of
                        VNull => "(" ^ String.concatWith " " (List.rev acc) ^ ")"
                      | VPair (ca, cd, _) =>
                          let
                            val aStr = go (!ca, depth + 1)
                            val next = !cd
                          in
                            case (useCycles, findShared next) of
                              (true, SOME _) =>
                                "(" ^ String.concatWith " " (List.rev (aStr :: acc)) ^ " . " ^ go (next, depth + 1) ^ ")"
                            | _ => walk (next, aStr :: acc)
                          end
                      | _ => "(" ^ String.concatWith " " (List.rev acc) ^ " . " ^ go (cur, depth + 1) ^ ")"
                  in
                    walk (v, [])
                  end
              in
                case (useCycles, findShared v) of
                  (true, SOME id) =>
                    if List.exists (fn x => eqVal (x, v)) (!emitted) then
                      "#" ^ Int.toString id ^ "#"
                    else (
                      emitted := v :: !emitted;
                      "#" ^ Int.toString id ^ "=" ^ emitBody ()
                    )
                | _ => emitBody ()
              end
          | VVec (arr, _) =>
              let
                fun emitBody () =
                  let
                    val xs = Array.foldr (fn (x, acc) => go (x, depth + 1) :: acc) [] arr
                  in
                    "#(" ^ String.concatWith " " xs ^ ")"
                  end
              in
                case (useCycles, findShared v) of
                  (true, SOME id) =>
                    if List.exists (fn x => eqVal (x, v)) (!emitted) then
                      "#" ^ Int.toString id ^ "#"
                    else (
                      emitted := v :: !emitted;
                      "#" ^ Int.toString id ^ "=" ^ emitBody ()
                    )
                | _ => emitBody ()
              end
    in
      go (v0, 0)
    end

  (* ---- Port I/O and Scheme datum reader ---- *)

  fun readUtf8FromStream (strm : TextIO.instream) : int option =
    case TextIO.input1 strm of
      NONE => NONE
    | SOME c0 =>
        let val b0 = Char.ord c0 in
          if b0 < 0x80 then SOME b0
          else
            let
              val len =
                if b0 >= 0xC2 andalso b0 <= 0xDF then 2
                else if b0 >= 0xE0 andalso b0 <= 0xEF then 3
                else if b0 >= 0xF0 andalso b0 <= 0xF4 then 4
                else 1
              fun readBytes (1, acc) = acc
                | readBytes (k, acc) =
                    case TextIO.input1 strm of
                      NONE => acc
                    | SOME c => readBytes (k - 1, acc ^ String.str c)
            in
              if len = 1 then SOME Utf8.replacement
              else
                let val bytes = readBytes (len, String.str c0) in
                  case Utf8.decode (bytes, 0) of
                    SOME (cp, _) => SOME cp
                  | NONE => SOME Utf8.replacement
                end
            end
        end

  fun portPeekChar ({dir, closed, peeked, kind, ...} : {id : int, dir : port_dir, closed : bool ref, peeked : int option ref, kind : port_kind}) : int option =
    if !closed then raise Fail "port is closed"
    else if dir <> PortIn then raise Fail "expected input port"
    else
      case !peeked of
        SOME cp => SOME cp
      | NONE =>
          let
            val cpOpt =
              case kind of
                PkStdIn => readUtf8FromStream TextIO.stdIn
              | PkFileIn strm => readUtf8FromStream strm
              | PkStrIn {data, pos} =>
                  if !pos >= String.size data then NONE
                  else
                    let val (cp, step) = Utf8.next (data, !pos) in
                      pos := !pos + step;
                      SOME cp
                    end
              | _ => raise Fail "expected input port"
          in
            peeked := cpOpt;
            cpOpt
          end

  fun portReadChar ({dir, closed, peeked, kind, ...} : {id : int, dir : port_dir, closed : bool ref, peeked : int option ref, kind : port_kind}) : int option =
    if !closed then raise Fail "port is closed"
    else if dir <> PortIn then raise Fail "expected input port"
    else
      case !peeked of
        SOME cp => (peeked := NONE; SOME cp)
      | NONE =>
          case kind of
            PkStdIn => readUtf8FromStream TextIO.stdIn
          | PkFileIn strm => readUtf8FromStream strm
          | PkStrIn {data, pos} =>
              if !pos >= String.size data then NONE
              else
                let val (cp, step) = Utf8.next (data, !pos) in
                  pos := !pos + step;
                  SOME cp
                end
          | _ => raise Fail "expected input port"

  fun portCharReady ({dir, closed, peeked, kind, ...} : {id : int, dir : port_dir, closed : bool ref, peeked : int option ref, kind : port_kind}) : bool =
    if !closed then raise Fail "port is closed"
    else if dir <> PortIn then raise Fail "expected input port"
    else if Option.isSome (!peeked) then true
    else
      case kind of
        PkStdIn => Option.isSome (TextIO.canInput (TextIO.stdIn, 1))
      | PkFileIn strm => Option.isSome (TextIO.canInput (strm, 1))
      | PkStrIn _ => true
      | _ => raise Fail "expected input port"

  fun portWriteStr (vm : vm, {dir, closed, kind, ...} : {id : int, dir : port_dir, closed : bool ref, peeked : int option ref, kind : port_kind}, s : string) : unit =
    if !closed then raise Fail "port is closed"
    else if dir <> PortOut then raise Fail "expected output port"
    else
      case kind of
        PkStdOut => (
          TextIO.output (TextIO.stdOut, s);
          case !(#transcript vm) of
            SOME tr => TextIO.output (tr, s)
          | NONE => ()
        )
      | PkStdErr => TextIO.output (TextIO.stdErr, s)
      | PkFileOut strm => TextIO.output (strm, s)
      | PkStrOut buf => CharBuf.pushString (buf, s)
      | _ => raise Fail "expected output port"

  fun isBinaryPortKind (PkBinFileIn _) = true
    | isBinaryPortKind (PkBinFileOut _) = true
    | isBinaryPortKind _ = false

  fun binPortPeekU8 ({dir, closed, peeked, kind, ...} : {id : int, dir : port_dir, closed : bool ref, peeked : int option ref, kind : port_kind}) : int option =
    if !closed then raise Fail "port is closed"
    else if dir <> PortIn then raise Fail "expected binary input port"
    else
      case !peeked of
        SOME b => SOME b
      | NONE =>
          (case kind of
             PkBinFileIn strm =>
               (case BinIO.input1 strm of
                  NONE => NONE
                | SOME w =>
                    let val b = Word8.toInt w in
                      peeked := SOME b;
                      SOME b
                    end)
           | _ => raise Fail "expected binary input port")

  fun binPortReadU8 ({dir, closed, peeked, kind, ...} : {id : int, dir : port_dir, closed : bool ref, peeked : int option ref, kind : port_kind}) : int option =
    if !closed then raise Fail "port is closed"
    else if dir <> PortIn then raise Fail "expected binary input port"
    else
      case !peeked of
        SOME b => (peeked := NONE; SOME b)
      | NONE =>
          (case kind of
             PkBinFileIn strm => Option.map Word8.toInt (BinIO.input1 strm)
           | _ => raise Fail "expected binary input port")

  fun binPortU8Ready ({dir, closed, peeked, kind, ...} : {id : int, dir : port_dir, closed : bool ref, peeked : int option ref, kind : port_kind}) : bool =
    if !closed then raise Fail "port is closed"
    else if dir <> PortIn then raise Fail "expected binary input port"
    else if Option.isSome (!peeked) then true
    else
      case kind of
        PkBinFileIn strm => Option.isSome (BinIO.canInput (strm, 1))
      | _ => raise Fail "expected binary input port"

  fun binPortWriteU8 ({dir, closed, kind, ...} : {id : int, dir : port_dir, closed : bool ref, peeked : int option ref, kind : port_kind}, b : int) : unit =
    if !closed then raise Fail "port is closed"
    else if dir <> PortOut then raise Fail "expected binary output port"
    else
      case kind of
        PkBinFileOut strm => BinIO.output1 (strm, Word8.fromInt b)
      | _ => raise Fail "expected binary output port"

  fun portFlush ({dir, closed, kind, ...} : {id : int, dir : port_dir, closed : bool ref, peeked : int option ref, kind : port_kind}) : unit =
    if !closed then raise Fail "port is closed"
    else if dir <> PortOut then raise Fail "expected output port"
    else
      case kind of
        PkStdOut => TextIO.flushOut TextIO.stdOut
      | PkStdErr => TextIO.flushOut TextIO.stdErr
      | PkFileOut strm => TextIO.flushOut strm
      | PkBinFileOut strm => BinIO.flushOut strm
      | PkStrOut _ => ()
      | _ => raise Fail "expected output port"

  fun portReadDatum (p) : value =
    let
      val labels : value IntMap.map ref = ref IntMap.empty

      fun isWs (cp : int) : bool =
        cp = 32 orelse cp = 9 orelse cp = 10 orelse cp = 13 orelse cp = 11 orelse cp = 12 orelse cp = 0x85

      fun isDelim (cp : int) : bool =
        isWs cp orelse cp = 40 orelse cp = 41 orelse cp = 91 orelse cp = 93
        orelse cp = 34 orelse cp = 59 orelse cp = 39 orelse cp = 96 orelse cp = 44

      fun skipLineComment () =
        case portReadChar p of
          NONE => ()
        | SOME 10 => ()
        | SOME _ => skipLineComment ()

      fun skipBlockComment (depth : int) =
        if depth <= 0 then ()
        else
          case portReadChar p of
            NONE => raise Fail "read: unterminated block comment"
          | SOME 35 (* # *) =>
              (case portPeekChar p of
                 SOME 124 (* | *) => (ignore (portReadChar p); skipBlockComment (depth + 1))
               | _ => skipBlockComment depth)
          | SOME 124 (* | *) =>
              (case portPeekChar p of
                 SOME 35 (* # *) => (ignore (portReadChar p); skipBlockComment (depth - 1))
               | _ => skipBlockComment depth)
          | SOME _ => skipBlockComment depth

      fun skipWs () : unit =
        case portPeekChar p of
          NONE => ()
        | SOME cp =>
            if isWs cp then (ignore (portReadChar p); skipWs ())
            else if cp = 59 (* ; *) then (ignore (portReadChar p); skipLineComment (); skipWs ())
            else ()

      fun readToken (firstCp : int) : string =
        let
          val buf = CharBuf.new 16
          val () = CharBuf.pushString (buf, Utf8.encode firstCp)
          fun loop () =
            case portPeekChar p of
              NONE => CharBuf.contents buf
            | SOME cp =>
                if isDelim cp then CharBuf.contents buf
                else (
                  ignore (portReadChar p);
                  CharBuf.pushString (buf, Utf8.encode cp);
                  loop ()
                )
        in
          loop ()
        end

      fun hexDigitVal (cp : int) : int option =
        if cp >= 48 andalso cp <= 57 then SOME (cp - 48)
        else if cp >= 65 andalso cp <= 70 then SOME (cp - 55)
        else if cp >= 97 andalso cp <= 102 then SOME (cp - 87)
        else NONE

      fun readHexUntilSemi () : int =
        let
          fun loop (acc, cnt) =
            case portReadChar p of
              NONE => raise Fail "read: unterminated \\x escape"
            | SOME 59 (* ; *) =>
                if cnt = 0 then raise Fail "read: empty \\x escape"
                else if Utf8.isScalar acc then acc
                else raise Fail "read: invalid Unicode scalar in \\x escape"
            | SOME cp =>
                case hexDigitVal cp of
                  SOME d =>
                    let val nxt = acc * 16 + d in
                      if nxt > 0x10FFFF then raise Fail "read: \\x escape out of range"
                      else loop (nxt, cnt + 1)
                    end
                | NONE => raise Fail "read: invalid hex digit in \\x escape"
        in
          loop (0, 0)
        end

      fun readStrLit () : value =
        let
          val acc : int list ref = ref []
          fun loop () =
            case portReadChar p of
              NONE => raise Fail "read: unterminated string literal"
            | SOME 34 (* " *) =>
                VStr (Array.fromList (List.rev (!acc)), false)
            | SOME 92 (* \ *) =>
                (case portReadChar p of
                   NONE => raise Fail "read: unterminated string escape"
                 | SOME 34 => (acc := 34 :: !acc; loop ())
                 | SOME 92 => (acc := 92 :: !acc; loop ())
                 | SOME 110 (* n *) => (acc := 10 :: !acc; loop ())
                 | SOME 114 (* r *) => (acc := 13 :: !acc; loop ())
                 | SOME 116 (* t *) => (acc := 9 :: !acc; loop ())
                 | SOME 97 (* a *) => (acc := 7 :: !acc; loop ())
                 | SOME 98 (* b *) => (acc := 8 :: !acc; loop ())
                 | SOME 120 (* x *) => (acc := readHexUntilSemi () :: !acc; loop ())
                 | SOME cp => (acc := cp :: !acc; loop ()))
            | SOME cp => (acc := cp :: !acc; loop ())
        in
          loop ()
        end

      fun readEscapedSym () : value =
        let
          val buf = CharBuf.new 16
          fun loop () =
            case portReadChar p of
              NONE => raise Fail "read: unterminated symbol literal"
            | SOME 124 (* | *) => VSym (CharBuf.contents buf)
            | SOME 92 (* \ *) =>
                (case portReadChar p of
                   NONE => raise Fail "read: unterminated symbol escape"
                 | SOME 110 => (CharBuf.pushChar (buf, #"\n"); loop ())
                 | SOME 114 => (CharBuf.pushChar (buf, #"\r"); loop ())
                 | SOME 116 => (CharBuf.pushChar (buf, #"\t"); loop ())
                 | SOME 120 => (CharBuf.pushString (buf, Utf8.encode (readHexUntilSemi ())); loop ())
                 | SOME cp => (CharBuf.pushString (buf, Utf8.encode cp); loop ()))
            | SOME cp => (CharBuf.pushString (buf, Utf8.encode cp); loop ())
        in
          loop ()
        end

      fun readCharLit () : value =
        case portReadChar p of
          NONE => raise Fail "read: unexpected EOF in character literal"
        | SOME cp =>
            if isDelim cp then VChar cp
            else
              let
                val tok = readToken cp
                val low = asciiLowerStr tok
              in
                if String.size tok = 1 then VChar cp
                else if low = "space" then VChar 32
                else if low = "newline" then VChar 10
                else if low = "tab" then VChar 9
                else if low = "return" then VChar 13
                else if low = "null" orelse low = "nul" then VChar 0
                else if low = "alarm" then VChar 7
                else if low = "backspace" then VChar 8
                else if low = "escape" then VChar 27
                else if low = "delete" then VChar 127
                else if String.size low >= 2 andalso String.sub (low, 0) = #"x" then
                  let val hex = String.extract (low, 1, NONE) in
                    case parseDigits (16, hex) of
                      SOME z =>
                        let val n = IntInf.toInt z in
                          if Utf8.isScalar n then VChar n
                          else raise Fail ("read: invalid character code #\\" ^ tok)
                        end
                    | NONE => raise Fail ("read: invalid character name #\\" ^ tok)
                  end
                else raise Fail ("read: unknown character name #\\" ^ tok)
              end

      fun readList (closeCp : int) : value =
        let
          fun loop () = (
            skipWs ();
            case portPeekChar p of
              NONE => raise Fail "read: unterminated list"
            | SOME cp =>
                if cp = closeCp then (ignore (portReadChar p); VNull)
                else
                  let
                    val elem = readOne ()
                  in
                    case elem of
                      VSym "." =>
                        let
                          val tail = readOne ()
                          val () = skipWs ()
                        in
                          case portReadChar p of
                            SOME c2 => if c2 = closeCp then tail else raise Fail "read: expected closing paren after dotted tail"
                          | NONE => raise Fail "read: unterminated dotted list"
                        end
                    | _ =>
                        (case elem of
                           VEof => raise Fail "read: unterminated list"
                         | _ => VPair (ref elem, ref (loop ()), true))
                  end
          )
        in
          loop ()
        end

      and readVec () : value =
        let
          fun loop acc = (
            skipWs ();
            case portPeekChar p of
              NONE => raise Fail "read: unterminated vector"
            | SOME 41 (* ) *) => (ignore (portReadChar p); VVec (Array.fromList (List.rev acc), true))
            | SOME _ =>
                let val x = readOne () in
                  case x of
                    VEof => raise Fail "read: unterminated vector"
                  | _ => loop (x :: acc)
                end
          )
        in
          loop []
        end

      and readBytevec () : value =
        let
          fun loop acc = (
            skipWs ();
            case portPeekChar p of
              NONE => raise Fail "read: unterminated bytevector"
            | SOME 41 (* ) *) =>
                (ignore (portReadChar p);
                 let
                   val xs = List.rev acc
                   val arr = Word8Array.array (List.length xs, 0w0)
                   fun fill (_, []) = ()
                     | fill (i, b :: bs) = (Word8Array.update (arr, i, Word8.fromInt b); fill (i + 1, bs))
                   val () = fill (0, xs)
                 in
                   VBytes (arr, true)
                 end)
            | SOME _ =>
                case readOne () of
                  VInt z =>
                    let val n = IntInf.toInt z in
                      if n < 0 orelse n > 255 then raise Fail "read: bytevector element out of range 0..255"
                      else loop (n :: acc)
                    end
                | _ => raise Fail "read: expected byte integer in bytevector"
          )
        in
          loop []
        end

      and readSharp () : value =
        case portReadChar p of
          NONE => raise Fail "read: unexpected EOF after #"
        | SOME 124 (* | *) => (skipBlockComment 1; readOne ())
        | SOME 59 (* ; *) => (ignore (readOne ()); readOne ())
        | SOME 40 (* ( *) => readVec ()
        | SOME 92 (* \ *) => readCharLit ()
        | SOME 33 (* ! *) =>
            let val dir = asciiLowerStr (readToken 33) in
              if dir = "!fold-case" orelse dir = "!no-fold-case" orelse dir = "!r6rs" then
                readOne ()
              else raise Fail ("read: unknown directive #" ^ dir)
            end
        | SOME cp =>
            let
              val tok = readToken cp
              val low = asciiLowerStr tok
            in
              if low = "t" orelse low = "true" then VBool true
              else if low = "f" orelse low = "false" then VBool false
              else if low = "u8" orelse low = "vu8" then
                (case portReadChar p of
                   SOME 40 => readBytevec ()
                 | _ => raise Fail ("read: expected ( after #" ^ tok))
              else if String.isSuffix "=" tok andalso String.size tok >= 2 then
                let
                  val numStr = String.substring (tok, 0, String.size tok - 1)
                in
                  case Int.fromString numStr of
                    SOME lbl =>
                      let
                        val placeholder = VPair (ref VNull, ref VNull, true)
                        val () = labels := IntMap.insert (!labels, lbl, placeholder)
                        val datum = readOne ()
                      in
                        (case (placeholder, datum) of
                           (VPair (pa, pb, _), VPair (da, db, _)) =>
                             (pa := !da; pb := !db; labels := IntMap.insert (!labels, lbl, placeholder); placeholder)
                         | _ => (labels := IntMap.insert (!labels, lbl, datum); datum))
                      end
                  | NONE => raise Fail ("read: invalid datum label #" ^ tok)
                end
              else if String.isSuffix "#" tok andalso String.size tok >= 2 then
                let
                  val numStr = String.substring (tok, 0, String.size tok - 1)
                in
                  case Int.fromString numStr of
                    SOME lbl =>
                      (case IntMap.find (!labels, lbl) of
                         SOME v => v
                       | NONE => raise Fail ("read: undefined datum label #" ^ tok))
                  | NONE => raise Fail ("read: invalid datum label #" ^ tok)
                end
              else
                case parseSchemeNumber ("#" ^ tok, 10) of
                  SOME num => num
                | NONE => raise Fail ("read: invalid # syntax #" ^ tok)
            end

      and readOne () : value = (
        skipWs ();
        case portReadChar p of
          NONE => VEof
        | SOME 40 (* ( *) => readList 41
        | SOME 91 (* [ *) => readList 93
        | SOME 41 (* ) *) => raise Fail "read: unexpected closing parenthesis"
        | SOME 93 (* ] *) => raise Fail "read: unexpected closing bracket"
        | SOME 34 (* " *) => readStrLit ()
        | SOME 124 (* | *) => readEscapedSym ()
        | SOME 39 (* ' *) =>
            let val d = readOne () in
              case d of
                VEof => raise Fail "read: unexpected EOF after quote"
              | _ => VPair (ref (VSym "quote"), ref (VPair (ref d, ref VNull, true)), true)
            end
        | SOME 96 (* quasiquote *) =>
            let val d = readOne () in
              case d of
                VEof => raise Fail "read: unexpected EOF after quasiquote"
              | _ => VPair (ref (VSym "quasiquote"), ref (VPair (ref d, ref VNull, true)), true)
            end
        | SOME 44 (* , *) =>
            let
              val sym =
                case portPeekChar p of
                  SOME 64 (* @ *) => (ignore (portReadChar p); "unquote-splicing")
                | _ => "unquote"
              val d = readOne ()
            in
              case d of
                VEof => raise Fail "read: unexpected EOF after unquote"
              | _ => VPair (ref (VSym sym), ref (VPair (ref d, ref VNull, true)), true)
            end
        | SOME 35 (* # *) => readSharp ()
        | SOME cp =>
            let val tok = readToken cp in
              if tok = "." then VSym "."
              else
                case parseSchemeNumber (tok, 10) of
                  SOME num => num
                | NONE => VSym tok
            end
      )
    in
      readOne ()
    end

  (* ---- Built-in PrimOp implementations ---- *)

  fun makeErrorVal (msg : string, irritants : value list) : value =
    VPair (ref (VSym "error"),
           ref (VPair (ref (VStr (Array.fromList (Utf8.explode msg), false)),
                       ref (List.foldr (fn (x, acc) => VPair (ref x, ref acc, false)) VNull irritants),
                       false)),
           false)

  fun listToSml (v : value) : value list option =
    let
      fun loop (VNull, acc, _) = SOME (List.rev acc)
        | loop (VPair (ca, cd, _), acc, fuel) =
            if fuel <= 0 then NONE
            else loop (!cd, !ca :: acc, fuel - 1)
        | loop _ = NONE
    in
      loop (v, [], 1000000)
    end

  fun smlToList (xs : value list) : value =
    List.foldr (fn (x, acc) => VPair (ref x, ref acc, true)) VNull xs

  fun isRealNumber (VInt _) = true
    | isRealNumber (VRat _) = true
    | isRealNumber (VFlo _) = true
    | isRealNumber (VComp (_, im)) = realValZero im
    | isRealNumber _ = false

  fun isRationalNumber (VInt _) = true
    | isRationalNumber (VRat _) = true
    | isRationalNumber (VFlo f) = Real.isFinite f
    | isRationalNumber (VComp (re, im)) =
        realValZero im andalso (case re of RFlo f => Real.isFinite f | _ => true)
    | isRationalNumber _ = false

  fun isIntegerNumber (VInt _) = true
    | isIntegerNumber (VRat r) = Rational.isInt r
    | isIntegerNumber (VFlo f) = Real.isFinite f andalso Real.== (Real.realTrunc f, f)
    | isIntegerNumber (VComp (re, im)) =
        realValZero im andalso
        (case re of
           RInt _ => true
         | RRat r => Rational.isInt r
         | RFlo f => Real.isFinite f andalso Real.== (Real.realTrunc f, f))
    | isIntegerNumber _ = false

  fun isExactNumber (VInt _) = true
    | isExactNumber (VRat _) = true
    | isExactNumber (VFlo _) = false
    | isExactNumber (VComp (re, im)) = realValIsExact re andalso realValIsExact im
    | isExactNumber _ = false

  fun evalPrimOp (vm : vm, name : string, args : value list) : prim_result =
    let
      fun err m = PrimRaise (makeErrorVal (name ^ ": " ^ m, args))
      fun ok v = PrimVal v
      fun intToFix z =
        if z >= ~4611686018427387904 andalso z <= 4611686018427387903 then SOME z
        else NONE

      fun foldNums (init : value, step : value * value -> value, xs : value list) : prim_result =
        let
          fun loop (acc, []) = ok acc
            | loop (acc, y :: rest) = loop (step (acc, y), rest)
        in
          loop (init, xs)
        end handle Div => err "division by zero"
                 | Domain => err "invalid numeric argument"
                 | Overflow => err "numeric overflow"

      fun addVal (a, b) =
        case (valueToComp a, valueToComp b) of
          (SOME (r1, i1), SOME (r2, i2)) =>
            if realValZero i1 andalso realValZero i2 then
              realValToValue (addRV (r1, r2))
            else
              makeComp (addRV (r1, r2), addRV (i1, i2))
        | _ => raise Domain

      fun subVal (a, b) =
        case (valueToComp a, valueToComp b) of
          (SOME (r1, i1), SOME (r2, i2)) =>
            if realValZero i1 andalso realValZero i2 then
              realValToValue (subRV (r1, r2))
            else
              makeComp (subRV (r1, r2), subRV (i1, i2))
        | _ => raise Domain

      fun negVal a =
        case valueToComp a of
          SOME (re, im) =>
            if realValZero im then realValToValue (negRV re)
            else makeComp (negRV re, negRV im)
        | NONE => raise Domain

      fun mulVal (a, b) =
        case (valueToComp a, valueToComp b) of
          (SOME (r1, i1), SOME (r2, i2)) =>
            if realValZero i1 andalso realValZero i2 then
              realValToValue (mulRV (r1, r2))
            else
              makeComp (subRV (mulRV (r1, r2), mulRV (i1, i2)),
                        addRV (mulRV (r1, i2), mulRV (i1, r2)))
        | _ => raise Domain

      fun divVal (a, b) =
        case (valueToComp a, valueToComp b) of
          (SOME (r1, i1), SOME (r2, i2)) =>
            if realValZero i1 andalso realValZero i2 then
              realValToValue (divRV (r1, r2))
            else if realValIsExact r1 andalso realValIsExact i1 andalso
                    realValIsExact r2 andalso realValIsExact i2 then
              let
                val denom = addRV (mulRV (r2, r2), mulRV (i2, i2))
              in
                if realValZero denom then raise Div
                else
                  let
                    val re = divRV (addRV (mulRV (r1, r2), mulRV (i1, i2)), denom)
                    val im = divRV (subRV (mulRV (i1, r2), mulRV (r1, i2)), denom)
                  in
                    makeComp (re, im)
                  end
              end
            else
              let
                val z1 = {re = realValToReal r1, im = realValToReal i1}
                val z2 = {re = realValToReal r2, im = realValToReal i2}
                val q = Complex.div (z1, z2)
              in
                makeComp (RFlo (#re q), RFlo (#im q))
              end
        | _ => raise Domain

      fun isZeroRV (RInt z) = z = 0
        | isZeroRV (RRat q) = Rational.isZero q
        | isZeroRV (RFlo f) = Real.== (f, 0.0)

      fun isExactSqrtInt (n : IntInf.int) : IntInf.int option =
        if n < 0 then NONE
        else if n = 0 then SOME 0
        else
          let
            val bits = IntInf.log2 n
            val g0 = IntInf.<< (IntInf.fromInt 1, Word.fromInt (bits div 2 + 1))
            fun newton x =
              let val y = IntInf.quot (x + IntInf.quot (n, x), 2) in
                if y >= x then x else newton y
              end
            val s = newton g0
          in
            if s * s = n then SOME s else NONE
          end

      fun csqrt ({re = x, im = y} : Complex.t) : Complex.t =
        if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
        else if Real.== (x, 0.0) andalso Real.== (y, 0.0) then {re = 0.0, im = Real.copySign (0.0, y)}
        else if not (Real.isFinite y) andalso not (Real.isNan y) then {re = Real.posInf, im = y}
        else if not (Real.isFinite x) andalso not (Real.isNan x) then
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

      fun sqrtVal (v : value) : prim_result =
        case v of
          VInt n =>
            if n >= 0 then
              (case isExactSqrtInt n of
                 SOME s => ok (VInt s)
               | NONE => ok (VFlo (Math.sqrt (Real.fromLargeInt n))))
            else
              (case isExactSqrtInt (~n) of
                 SOME s => ok (makeComp (RInt 0, RInt s))
               | NONE => ok (makeComp (RFlo 0.0, RFlo (Math.sqrt (Real.fromLargeInt (~n))))))
        | VRat q =>
            if Rational.sign q >= 0 then
              (case (isExactSqrtInt (Rational.num q), isExactSqrtInt (Rational.den q)) of
                 (SOME sn, SOME sd) => ok (normalizeRat (Rational.make (sn, sd)))
               | _ => ok (VFlo (Math.sqrt (Rational.toReal q))))
            else
              let val z = csqrt {re = Rational.toReal q, im = 0.0} in
                ok (makeComp (RFlo (#re z), RFlo (#im z)))
              end
        | VFlo f =>
            if Real.isNan f then ok (VFlo nanVal)
            else if Real.== (f, 0.0) then ok (VFlo f)
            else if f > 0.0 then ok (VFlo (Math.sqrt f))
            else ok (makeComp (RFlo 0.0, RFlo (Math.sqrt (~f))))
        | VComp (re, im) =>
            if realValZero im then sqrtVal (realValToValue re)
            else
              let val z = csqrt {re = realValToReal re, im = realValToReal im} in
                ok (makeComp (RFlo (#re z), RFlo (#im z)))
              end
        | _ => err "expected number"

      fun powCompExact (re : real_val, im : real_val, n : IntInf.int) : value =
        let
          val neg = n < 0
          val absN = IntInf.abs n
          fun mulC ((r1, i1), (r2, i2)) =
            (subRV (mulRV (r1, r2), mulRV (i1, i2)), addRV (mulRV (r1, i2), mulRV (i1, r2)))
          fun loop (b, k, acc) =
            if k = 0 then acc
            else
              let val acc' = if k mod 2 = 1 then mulC (acc, b) else acc in
                if k = 1 then acc'
                else loop (mulC (b, b), IntInf.quot (k, 2), acc')
              end
          val (rr, ri) = loop ((re, im), absN, (RInt 1, RInt 0))
          val res = makeComp (rr, ri)
        in
          if neg then divVal (VInt 1, res) else res
        end

      fun exptVal (a : value, b : value) : prim_result =
        case (valueToComp a, valueToComp b) of
          (SOME (r1, i1), SOME (r2, i2)) =>
            let
              val exactA = realValIsExact r1 andalso realValIsExact i1
              val exactB = realValIsExact r2 andalso realValIsExact i2
            in
              if isZeroRV r2 andalso isZeroRV i2 then
                ok (if exactA andalso exactB then VInt 1 else VFlo 1.0)
              else if isZeroRV r1 andalso isZeroRV i1 then
                if (cmpRV (r2, RInt 0) = GREATER handle IEEEReal.Unordered => false) then
                  ok (if exactA andalso exactB then VInt 0 else VFlo 0.0)
                else
                  err "division by zero"
              else if exactA andalso exactB andalso realValZero i2 andalso
                      (case r2 of RInt _ => true | RRat q => Rational.isInt q | _ => false) then
                (let
                   val expZ = case r2 of RInt z => z | RRat q => Rational.num q | _ => 0
                 in
                   if realValZero i1 then
                     let
                       val qa = realValToRat r1
                       val ei = IntInf.toInt expZ handle Overflow => raise Domain
                     in
                       ok (normalizeRat (Rational.pow (qa, ei)))
                     end
                   else
                     ok (powCompExact (r1, i1, expZ))
                 end handle Div => err "division by zero" | Domain => err "exponent too large")
              else if realValZero i1 andalso realValZero i2 andalso realValToReal r1 >= 0.0 then
                ok (VFlo (Real.Math.pow (realValToReal r1, realValToReal r2)))
              else
                let
                  val z1 = {re = realValToReal r1, im = realValToReal i1}
                  val z2 = {re = realValToReal r2, im = realValToReal i2}
                  val w = Complex.pow (z1, z2)
                in
                  if realValZero i1 andalso realValZero i2 andalso Real.== (#im w, 0.0) then
                    ok (VFlo (#re w))
                  else
                    ok (makeComp (RFlo (#re w), RFlo (#im w)))
                end
            end
        | _ => err "expected numbers"

      fun cmpChain (pred : real_val * real_val -> bool, xs : value list) : prim_result =
        let
          fun loop [] = ok (VBool true)
            | loop [_] = ok (VBool true)
            | loop (a :: (rest as b :: _)) =
                (case (valueToRealVal a, valueToRealVal b) of
                   (SOME ra, SOME rb) =>
                     if pred (ra, rb) then loop rest else ok (VBool false)
                 | _ => err "expected real number")
        in
          loop xs handle IEEEReal.Unordered => ok (VBool false)
        end

      fun eqChain (xs : value list) : prim_result =
        let
          fun numEq (a, b) =
            case (valueToComp a, valueToComp b) of
              (SOME (r1, i1), SOME (r2, i2)) => eqRV (r1, r2) andalso eqRV (i1, i2)
            | _ => raise Domain
          fun loop [] = ok (VBool true)
            | loop [_] = ok (VBool true)
            | loop (a :: (rest as b :: _)) =
                if numEq (a, b) then loop rest else ok (VBool false)
        in
          loop xs handle Domain => err "expected number"
        end

      fun gcdInt (a : IntInf.int, b : IntInf.int) : IntInf.int =
        let fun g (x, y) = if y = 0 then x else g (y, x mod y) in
          g (IntInf.abs a, IntInf.abs b)
        end

      fun lcmInt (a : IntInf.int, b : IntInf.int) : IntInf.int =
        if a = 0 orelse b = 0 then 0
        else IntInf.abs (IntInf.quot (a, gcdInt (a, b)) * b)

      fun toExactInt (v : value) : (IntInf.int * bool) option =
        case v of
          VInt z => SOME (z, true)
        | VRat r => if Rational.isInt r then SOME (Rational.num r, true) else NONE
        | VFlo f =>
            if Real.isFinite f andalso Real.== (Real.realTrunc f, f) then
              (case Rational.fromRealExact f of
                 SOME r => if Rational.isInt r then SOME (Rational.num r, false) else NONE
               | NONE => NONE)
            else NONE
        | _ => NONE
    in
      case StringMap.find (#extraPrims vm, name) of
        SOME f => f args
      | NONE =>
      case (name, args) of
        ("$box", [v]) => ok (VBox (ref v))
      | ("$box-ref", [VBox r]) => ok (!r)
      | ("$box-ref", _) => err "expected box"
      | ("$box-set!", [VBox r, v]) => (r := v; ok VVoid)
      | ("$box-set!", _) => err "expected box"
      | ("$uninit", []) => ok VUninit
      | ("$check-init", [VUninit, VSym sym]) =>
          err ("attempt to reference uninitialized variable " ^ sym)
      | ("$check-init", [VUninit, _]) =>
          err "attempt to reference uninitialized variable"
      | ("$check-init", [v, _]) => ok v
      | ("$error", msg :: irritants) =>
          let
            val m = case msg of VStr (arr, _) => Utf8.implode (Array.foldr op:: [] arr)
                              | VSym s => s
                              | _ => valueToString msg
          in
            PrimRaise (makeErrorVal (m, irritants))
          end
      | ("error", msg :: irritants) =>
          let
            val m = case msg of VStr (arr, _) => Utf8.implode (Array.foldr op:: [] arr)
                              | VSym s => s
                              | _ => valueToString msg
          in
            PrimRaise (makeErrorVal (m, irritants))
          end
      | ("$case-lambda-error", _) => err "no matching case-lambda clause"
      | ("void", []) => ok VVoid

      (* Type predicates *)
      | ("null?", [VNull]) => ok (VBool true)
      | ("null?", [_]) => ok (VBool false)
      | ("pair?", [VPair _]) => ok (VBool true)
      | ("pair?", [_]) => ok (VBool false)
      | ("boolean?", [VBool _]) => ok (VBool true)
      | ("boolean?", [_]) => ok (VBool false)
      | ("char?", [VChar _]) => ok (VBool true)
      | ("char?", [_]) => ok (VBool false)
      | ("symbol?", [VSym _]) => ok (VBool true)
      | ("symbol?", [_]) => ok (VBool false)
      | ("string?", [VStr _]) => ok (VBool true)
      | ("string?", [_]) => ok (VBool false)
      | ("vector?", [VVec _]) => ok (VBool true)
      | ("vector?", [_]) => ok (VBool false)
      | ("bytevector?", [VBytes _]) => ok (VBool true)
      | ("bytevector?", [_]) => ok (VBool false)
      | ("procedure?", [VProc _]) => ok (VBool true)
      | ("procedure?", [VCont _]) => ok (VBool true)
      | ("procedure?", [VOpaque ex]) => ok (VBool (isOpaqueProcedure (vm, ex)))
      | ("procedure?", [_]) => ok (VBool false)
      | ("number?", [v]) => ok (VBool (Option.isSome (valueToComp v)))
      | ("complex?", [v]) => ok (VBool (Option.isSome (valueToComp v)))
      | ("real?", [v]) => ok (VBool (isRealNumber v))
      | ("rational?", [v]) => ok (VBool (isRationalNumber v))
      | ("integer?", [v]) => ok (VBool (isIntegerNumber v))
      | ("exact?", [v]) =>
          if Option.isSome (valueToComp v) then ok (VBool (isExactNumber v))
          else err "expected number"
      | ("inexact?", [v]) =>
          if Option.isSome (valueToComp v) then ok (VBool (not (isExactNumber v)))
          else err "expected number"
      | ("fixnum?", [VInt z]) => ok (VBool (Option.isSome (intToFix z)))
      | ("fixnum?", [_]) => ok (VBool false)
      | ("eof-object?", [VEof]) => ok (VBool true)
      | ("eof-object?", [_]) => ok (VBool false)
      | ("void?", [VVoid]) => ok (VBool true)
      | ("void?", [_]) => ok (VBool false)

      (* Equivalence *)
      | ("eq?", [a, b]) => ok (VBool (eqVal (a, b)))
      | ("eqv?", [a, b]) => ok (VBool (eqvVal (a, b)))
      | ("equal?", [a, b]) => ok (VBool (valueEq (a, b)))
      | ("not", [VBool false]) => ok (VBool true)
      | ("not", [_]) => ok (VBool false)
      | ("boolean=?", x :: xs) =>
          (case x of
             VBool b =>
               let
                 fun loop [] = ok (VBool true)
                   | loop (VBool b2 :: rest) = if b = b2 then loop rest else ok (VBool false)
                   | loop _ = err "expected boolean"
               in
                 loop xs
               end
           | _ => err "expected boolean")
      | ("symbol=?", x :: xs) =>
          (case x of
             VSym s =>
               let
                 fun loop [] = ok (VBool true)
                   | loop (VSym s2 :: rest) = if s = s2 then loop rest else ok (VBool false)
                   | loop _ = err "expected symbol"
               in
                 loop xs
               end
           | _ => err "expected symbol")

      (* Pairs & lists *)
      | ("cons", [a, b]) => ok (VPair (ref a, ref b, true))
      | ("car", [VPair (ca, _, _)]) => ok (!ca)
      | ("car", _) => err "expected pair"
      | ("cdr", [VPair (_, cd, _)]) => ok (!cd)
      | ("cdr", _) => err "expected pair"
      | ("set-car!", [VPair (ca, _, true), v]) => (ca := v; ok VVoid)
      | ("set-car!", [VPair (_, _, false), _]) => err "cannot mutate immutable literal pair"
      | ("set-car!", _) => err "expected mutable pair"
      | ("set-cdr!", [VPair (_, cd, true), v]) => (cd := v; ok VVoid)
      | ("set-cdr!", [VPair (_, _, false), _]) => err "cannot mutate immutable literal pair"
      | ("set-cdr!", _) => err "expected mutable pair"
      | ("list", xs) => ok (smlToList xs)
      | ("length", [v]) =>
          (case listToSml v of
             SOME xs => ok (VInt (IntInf.fromInt (List.length xs)))
           | NONE => err "expected proper list")
      | ("reverse", [v]) =>
          (case listToSml v of
             SOME xs => ok (smlToList (List.rev xs))
           | NONE => err "expected proper list")
      | ("list?", [v]) => ok (VBool (Option.isSome (listToSml v)))
      | ("append", []) => ok VNull
      | ("append", xs) =>
          let
            fun loop [last] = ok last
              | loop (l :: rest) =
                  (case listToSml l of
                     NONE => err "expected proper list"
                   | SOME elems =>
                       (case loop rest of
                          PrimVal tail =>
                            ok (List.foldr (fn (x, acc) => VPair (ref x, ref acc, true)) tail elems)
                        | e => e))
              | loop [] = ok VNull
          in
            loop xs
          end

      (* Arithmetic *)
      | ("+", []) => ok (VInt 0)
      | ("+", [x]) =>
          (case valueToComp x of
             SOME _ => ok x
           | NONE => err "expected number")
      | ("+", x :: xs) => foldNums (x, addVal, xs)
      | ("*", []) => ok (VInt 1)
      | ("*", [x]) =>
          (case valueToComp x of
             SOME _ => ok x
           | NONE => err "expected number")
      | ("*", x :: xs) => foldNums (x, mulVal, xs)
      | ("-", [x]) =>
          (ok (negVal x) handle Domain => err "expected number")
      | ("-", x :: xs) => foldNums (x, subVal, xs)
      | ("/", [x]) =>
          (ok (divVal (VInt 1, x))
           handle Div => err "division by zero" | Domain => err "expected number")
      | ("/", x :: xs) => foldNums (x, divVal, xs)
      | ("=", xs) => eqChain xs
      | ("<", xs) => cmpChain (fn (a, b) => cmpRV (a, b) = LESS, xs)
      | (">", xs) => cmpChain (fn (a, b) => cmpRV (a, b) = GREATER, xs)
      | ("<=", xs) => cmpChain (fn (a, b) => cmpRV (a, b) <> GREATER, xs)
      | (">=", xs) => cmpChain (fn (a, b) => cmpRV (a, b) <> LESS, xs)
      | ("zero?", [v]) =>
          (case valueToComp v of
             SOME (r, i) => ok (VBool (eqRV (r, RInt 0) andalso eqRV (i, RInt 0)))
           | NONE => err "expected number")
      | ("positive?", [v]) =>
          (case valueToRealVal v of
             SOME rv => (ok (VBool (cmpRV (rv, RInt 0) = GREATER)) handle IEEEReal.Unordered => ok (VBool false))
           | NONE => err "expected real number")
      | ("negative?", [v]) =>
          (case valueToRealVal v of
             SOME rv => (ok (VBool (cmpRV (rv, RInt 0) = LESS)) handle IEEEReal.Unordered => ok (VBool false))
           | NONE => err "expected real number")
      | ("even?", [v]) =>
          (case toExactInt v of
             SOME (z, _) => ok (VBool (z mod 2 = 0))
           | NONE => err "expected integer")
      | ("odd?", [v]) =>
          (case toExactInt v of
             SOME (z, _) => ok (VBool (z mod 2 <> 0))
           | NONE => err "expected integer")
      | ("abs", [v]) =>
          (case valueToRealVal v of
             SOME (RInt z) => ok (VInt (IntInf.abs z))
           | SOME (RRat q) => ok (normalizeRat (Rational.abs q))
           | SOME (RFlo f) => ok (VFlo (Real.abs f))
           | NONE => err "expected real number")
      | ("quotient", [a, b]) =>
          (case (toExactInt a, toExactInt b) of
             (SOME (za, ea), SOME (zb, eb)) =>
               if zb = 0 then err "division by zero"
               else
                 let val q = IntInf.quot (za, zb) in
                   if ea andalso eb then ok (VInt q) else ok (VFlo (Real.fromLargeInt q))
                 end
           | _ => err "expected integer")
      | ("remainder", [a, b]) =>
          (case (toExactInt a, toExactInt b) of
             (SOME (za, ea), SOME (zb, eb)) =>
               if zb = 0 then err "division by zero"
               else
                 let val r = IntInf.rem (za, zb) in
                   if ea andalso eb then ok (VInt r) else ok (VFlo (Real.fromLargeInt r))
                 end
           | _ => err "expected integer")
      | ("modulo", [a, b]) =>
          (case (toExactInt a, toExactInt b) of
             (SOME (za, ea), SOME (zb, eb)) =>
               if zb = 0 then err "division by zero"
               else
                 let val r = IntInf.mod (za, zb) in
                   if ea andalso eb then ok (VInt r) else ok (VFlo (Real.fromLargeInt r))
                 end
           | _ => err "expected integer")
      | ("min", x :: xs) =>
          let
            fun loop (cur, inexact, []) =
                  if inexact then ok (VFlo (realValToReal cur))
                  else ok (realValToValue cur)
              | loop (cur, inexact, y :: rest) =
                  (case valueToRealVal y of
                     NONE => err "expected real number"
                   | SOME ry =>
                       let val inx = inexact orelse not (realValIsExact ry) in
                         case (cur, ry) of
                           (RFlo f, _) =>
                             if Real.isNan f then ok (VFlo f)
                             else (case ry of
                                     RFlo f2 => if Real.isNan f2 then ok (VFlo f2)
                                                else if cmpRV (ry, cur) = LESS then loop (ry, inx, rest)
                                                else loop (cur, inx, rest)
                                   | _ => if cmpRV (ry, cur) = LESS then loop (ry, inx, rest)
                                          else loop (cur, inx, rest))
                         | (_, RFlo f2) =>
                             if Real.isNan f2 then ok (VFlo f2)
                             else if cmpRV (ry, cur) = LESS then loop (ry, inx, rest)
                             else loop (cur, inx, rest)
                         | _ =>
                             if cmpRV (ry, cur) = LESS then loop (ry, inx, rest)
                             else loop (cur, inx, rest)
                       end)
          in
            case valueToRealVal x of
              SOME rx => loop (rx, not (realValIsExact rx), xs)
            | NONE => err "expected real number"
          end
      | ("max", x :: xs) =>
          let
            fun loop (cur, inexact, []) =
                  if inexact then ok (VFlo (realValToReal cur))
                  else ok (realValToValue cur)
              | loop (cur, inexact, y :: rest) =
                  (case valueToRealVal y of
                     NONE => err "expected real number"
                   | SOME ry =>
                       let val inx = inexact orelse not (realValIsExact ry) in
                         case (cur, ry) of
                           (RFlo f, _) =>
                             if Real.isNan f then ok (VFlo f)
                             else (case ry of
                                     RFlo f2 => if Real.isNan f2 then ok (VFlo f2)
                                                else if cmpRV (ry, cur) = GREATER then loop (ry, inx, rest)
                                                else loop (cur, inx, rest)
                                   | _ => if cmpRV (ry, cur) = GREATER then loop (ry, inx, rest)
                                          else loop (cur, inx, rest))
                         | (_, RFlo f2) =>
                             if Real.isNan f2 then ok (VFlo f2)
                             else if cmpRV (ry, cur) = GREATER then loop (ry, inx, rest)
                             else loop (cur, inx, rest)
                         | _ =>
                             if cmpRV (ry, cur) = GREATER then loop (ry, inx, rest)
                             else loop (cur, inx, rest)
                       end)
          in
            case valueToRealVal x of
              SOME rx => loop (rx, not (realValIsExact rx), xs)
            | NONE => err "expected real number"
          end
      | ("gcd", xs) =>
          let
            fun loop (g, exact, []) =
                  if exact then ok (VInt g) else ok (VFlo (Real.fromLargeInt g))
              | loop (g, exact, y :: rest) =
                  (case toExactInt y of
                     SOME (zy, ey) => loop (gcdInt (g, zy), exact andalso ey, rest)
                   | NONE => err "expected integer")
          in
            loop (0, true, xs)
          end
      | ("lcm", xs) =>
          let
            fun loop (l, exact, []) =
                  if exact then ok (VInt l) else ok (VFlo (Real.fromLargeInt l))
              | loop (l, exact, y :: rest) =
                  (case toExactInt y of
                     SOME (zy, ey) => loop (lcmInt (l, zy), exact andalso ey, rest)
                   | NONE => err "expected integer")
          in
            loop (1, true, xs)
          end
      | ("fx+", [VInt a, VInt b]) =>
          (case (intToFix a, intToFix b, intToFix (a + b)) of
             (SOME _, SOME _, SOME s) => ok (VInt s)
           | _ => err "fixnum overflow")
      | ("fx+", _) => err "expected fixnums"
      | ("fx-", [VInt a, VInt b]) =>
          (case (intToFix a, intToFix b, intToFix (a - b)) of
             (SOME _, SOME _, SOME d) => ok (VInt d)
           | _ => err "fixnum overflow")
      | ("fx-", _) => err "expected fixnums"
      | ("fx*", [VInt a, VInt b]) =>
          (case (intToFix a, intToFix b, intToFix (a * b)) of
             (SOME _, SOME _, SOME p) => ok (VInt p)
           | _ => err "fixnum overflow")
      | ("fx*", _) => err "expected fixnums"
      | ("fx=?", xs) =>
          if List.all (fn VInt z => Option.isSome (intToFix z) | _ => false) xs then eqChain xs
          else err "expected fixnums"
      | ("fx<?", xs) =>
          if List.all (fn VInt z => Option.isSome (intToFix z) | _ => false) xs then
            cmpChain (fn (a, b) => cmpRV (a, b) = LESS, xs)
          else err "expected fixnums"
      | ("fx>?", xs) =>
          if List.all (fn VInt z => Option.isSome (intToFix z) | _ => false) xs then
            cmpChain (fn (a, b) => cmpRV (a, b) = GREATER, xs)
          else err "expected fixnums"
      | ("fx<=?", xs) =>
          if List.all (fn VInt z => Option.isSome (intToFix z) | _ => false) xs then
            cmpChain (fn (a, b) => cmpRV (a, b) <> GREATER, xs)
          else err "expected fixnums"
      | ("fx>=?", xs) =>
          if List.all (fn VInt z => Option.isSome (intToFix z) | _ => false) xs then
            cmpChain (fn (a, b) => cmpRV (a, b) <> LESS, xs)
          else err "expected fixnums"
      | ("exact", [v]) => evalPrimOp (vm, "inexact->exact", [v])
      | ("inexact->exact", [v]) =>
          (case valueToComp v of
             SOME (re, im) =>
               (ok (makeComp (RRat (realValToRat re), RRat (realValToRat im)))
                handle Domain => err "no exact representation for non-finite flonum")
           | NONE => err "expected number")
      | ("inexact", [v]) => evalPrimOp (vm, "exact->inexact", [v])
      | ("exact->inexact", [v]) =>
          (case valueToComp v of
             SOME (re, im) =>
               if realValZero im then ok (VFlo (realValToReal re))
               else ok (makeComp (realValToInexact re, realValToInexact im))
           | NONE => err "expected number")
      | ("numerator", [v]) =>
          (case valueToRealVal v of
             SOME (RInt z) => ok (VInt z)
           | SOME (RRat q) => ok (VInt (Rational.num q))
           | SOME (RFlo f) =>
               (case Rational.fromRealExact f of
                  SOME q => ok (VFlo (Real.fromLargeInt (Rational.num q)))
                | NONE => err "non-finite flonum has no numerator")
           | NONE => err "expected rational")
      | ("denominator", [v]) =>
          (case valueToRealVal v of
             SOME (RInt _) => ok (VInt 1)
           | SOME (RRat q) => ok (VInt (Rational.den q))
           | SOME (RFlo f) =>
               (case Rational.fromRealExact f of
                  SOME q => ok (VFlo (Real.fromLargeInt (Rational.den q)))
                | NONE => err "non-finite flonum has no denominator")
           | NONE => err "expected rational")
      | ("real-part", [v]) =>
          (case valueToComp v of
             SOME (re, _) => ok (realValToValue re)
           | NONE => err "expected number")
      | ("imag-part", [v]) =>
          (case valueToComp v of
             SOME (_, im) => ok (realValToValue im)
           | NONE => err "expected number")
      | ("make-rectangular", [a, b]) =>
          (case (valueToRealVal a, valueToRealVal b) of
             (SOME ra, SOME rb) => ok (makeComp (ra, rb))
           | _ => err "expected real numbers")
      | ("make-polar", [a, b]) =>
          (case (valueToRealVal a, valueToRealVal b) of
             (SOME ra, SOME rb) =>
               if realValZero rb then ok (realValToValue ra)
               else
                 let val z = Complex.polar (realValToReal ra, realValToReal rb) in
                   ok (makeComp (RFlo (#re z), RFlo (#im z)))
                 end
           | _ => err "expected real numbers")
      | ("sqrt", [v]) => sqrtVal v
      | ("expt", [a, b]) => exptVal (a, b)
      | ("square", [v]) =>
          (ok (mulVal (v, v)) handle Domain => err "expected number" | Overflow => err "overflow")
      | ("magnitude", [v]) =>
          (case valueToComp v of
             SOME (re, im) =>
               if realValZero im then
                 (case re of
                    RInt z => ok (VInt (IntInf.abs z))
                  | RRat q => ok (normalizeRat (Rational.abs q))
                  | RFlo f => ok (VFlo (Real.abs f)))
               else
                 ok (VFlo (Complex.abs {re = realValToReal re, im = realValToReal im}))
           | NONE => err "expected number")
      | ("angle", [v]) =>
          (case valueToComp v of
             SOME (re, im) =>
               ok (VFlo (Complex.arg {re = realValToReal re, im = realValToReal im}))
           | NONE => err "expected number")
      | ("number->string", [v]) =>
          (case numberToStringVal (v, 10) of
             FmtOk s => ok (VStr (Array.fromList (Utf8.explode s), true))
           | FmtErr m => err m)
      | ("number->string", [v, VInt z]) =>
          (let val rad = IntInf.toInt z in
             case numberToStringVal (v, rad) of
               FmtOk s => ok (VStr (Array.fromList (Utf8.explode s), true))
             | FmtErr m => err m
           end handle Overflow => err "invalid radix")
      | ("number->string", [_, _]) => err "expected exact integer radix"
      | ("string->number", [VStr (arr, _)]) =>
          let val s = Utf8.implode (Array.foldr op:: [] arr) in
            case parseSchemeNumber (s, 10) of
              SOME num => ok num
            | NONE => ok (VBool false)
          end
      | ("string->number", [VStr (arr, _), VInt z]) =>
          (let val rad = IntInf.toInt z in
             if rad = 2 orelse rad = 8 orelse rad = 10 orelse rad = 16 then
               let val s = Utf8.implode (Array.foldr op:: [] arr) in
                 case parseSchemeNumber (s, rad) of
                   SOME num => ok num
                 | NONE => ok (VBool false)
               end
             else err "invalid radix (must be 2, 8, 10, or 16)"
           end handle Overflow => err "invalid radix")
      | ("string->number", _) => err "expected string and optional integer radix"

      (* Characters *)
      | ("char->integer", [VChar c]) => ok (VInt (IntInf.fromInt c))
      | ("char->integer", _) => err "expected character"
      | ("integer->char", [VInt z]) =>
          (let val c = IntInf.toInt z in
             if Utf8.isScalar c then ok (VChar c)
             else err "integer out of Unicode scalar range"
           end handle Overflow => err "integer out of Unicode scalar range")
      | ("integer->char", _) => err "expected integer"
      | ("char=?", xs) =>
          let
            fun loop [] = ok (VBool true)
              | loop [_] = ok (VBool true)
              | loop (VChar a :: (rest as VChar b :: _)) =
                  if a = b then loop rest else ok (VBool false)
              | loop _ = err "expected character"
          in
            loop xs
          end
      | ("char<?", xs) =>
          let
            fun loop [] = ok (VBool true)
              | loop [_] = ok (VBool true)
              | loop (VChar a :: (rest as VChar b :: _)) =
                  if a < b then loop rest else ok (VBool false)
              | loop _ = err "expected character"
          in
            loop xs
          end
      | ("char>?", xs) =>
          let
            fun loop [] = ok (VBool true)
              | loop [_] = ok (VBool true)
              | loop (VChar a :: (rest as VChar b :: _)) =
                  if a > b then loop rest else ok (VBool false)
              | loop _ = err "expected character"
          in
            loop xs
          end
      | ("char<=?", xs) =>
          let
            fun loop [] = ok (VBool true)
              | loop [_] = ok (VBool true)
              | loop (VChar a :: (rest as VChar b :: _)) =
                  if a <= b then loop rest else ok (VBool false)
              | loop _ = err "expected character"
          in
            loop xs
          end
      | ("char>=?", xs) =>
          let
            fun loop [] = ok (VBool true)
              | loop [_] = ok (VBool true)
              | loop (VChar a :: (rest as VChar b :: _)) =
                  if a >= b then loop rest else ok (VBool false)
              | loop _ = err "expected character"
          in
            loop xs
          end

      (* Strings & symbols *)
      | ("make-string", [VInt k]) =>
          (let val n = IntInf.toInt k in
             if n < 0 then err "negative length"
             else ok (VStr (Array.array (n, 32), true))
           end handle Overflow => err "length out of range")
      | ("make-string", [VInt k, VChar c]) =>
          (let val n = IntInf.toInt k in
             if n < 0 then err "negative length"
             else ok (VStr (Array.array (n, c), true))
           end handle Overflow => err "length out of range")
      | ("string-length", [VStr (arr, _)]) => ok (VInt (IntInf.fromInt (Array.length arr)))
      | ("string-length", _) => err "expected string"
      | ("string-ref", [VStr (arr, _), VInt idx]) =>
          (let val i = IntInf.toInt idx in
             if i < 0 orelse i >= Array.length arr then err "index out of range"
             else ok (VChar (Array.sub (arr, i)))
           end handle Overflow => err "index out of range")
      | ("string-set!", [VStr (arr, true), VInt idx, VChar c]) =>
          (let val i = IntInf.toInt idx in
             if i < 0 orelse i >= Array.length arr then err "index out of range"
             else (Array.update (arr, i, c); ok VVoid)
           end handle Overflow => err "index out of range")
      | ("string-set!", [VStr (_, false), _, _]) => err "cannot mutate immutable string"
      | ("string=?", xs) =>
          let
            fun loop [] = ok (VBool true)
              | loop [_] = ok (VBool true)
              | loop (VStr (a, _) :: (rest as VStr (b, _) :: _)) =
                  if strEq (a, b) then loop rest else ok (VBool false)
              | loop _ = err "expected string"
          in
            loop xs
          end
      | ("string-append", xs) =>
          let
            fun collect ([], acc) =
                  let
                    val total = List.foldl (fn (a, s) => s + Array.length a) 0 acc
                    val out = Array.array (total, 0)
                    fun copy ([], _) = ()
                      | copy (a :: rest, pos) =
                          let val n = Array.length a in
                            Array.copy {src = a, dst = out, di = pos};
                            copy (rest, pos + n)
                          end
                  in
                    copy (List.rev acc, 0);
                    ok (VStr (out, true))
                  end
              | collect (VStr (a, _) :: rest, acc) = collect (rest, a :: acc)
              | collect _ = err "expected string"
          in
            collect (xs, [])
          end
      | ("substring", [VStr (arr, _), VInt start, VInt stop]) =>
          (let
             val i = IntInf.toInt start
             val j = IntInf.toInt stop
             val n = Array.length arr
           in
             if i < 0 orelse j < i orelse j > n then err "substring bounds out of range"
             else ok (VStr (Array.tabulate (j - i, fn k => Array.sub (arr, i + k)), true))
           end handle Overflow => err "substring bounds out of range")
      | ("symbol->string", [VSym s]) => ok (VStr (Array.fromList (Utf8.explode s), false))
      | ("symbol->string", _) => err "expected symbol"
      | ("string->symbol", [VStr (arr, _)]) =>
          ok (VSym (Utf8.implode (Array.foldr op:: [] arr)))
      | ("string->symbol", _) => err "expected string"

      (* Vectors *)
      | ("make-vector", [VInt k]) =>
          (let val n = IntInf.toInt k in
             if n < 0 then err "negative length"
             else ok (VVec (Array.array (n, VVoid), true))
           end handle Overflow => err "length out of range")
      | ("make-vector", [VInt k, fill]) =>
          (let val n = IntInf.toInt k in
             if n < 0 then err "negative length"
             else ok (VVec (Array.array (n, fill), true))
           end handle Overflow => err "length out of range")
      | ("vector", xs) => ok (VVec (Array.fromList xs, true))
      | ("vector-length", [VVec (arr, _)]) => ok (VInt (IntInf.fromInt (Array.length arr)))
      | ("vector-length", _) => err "expected vector"
      | ("vector-ref", [VVec (arr, _), VInt idx]) =>
          (let val i = IntInf.toInt idx in
             if i < 0 orelse i >= Array.length arr then err "index out of range"
             else ok (Array.sub (arr, i))
           end handle Overflow => err "index out of range")
      | ("vector-set!", [VVec (arr, true), VInt idx, v]) =>
          (let val i = IntInf.toInt idx in
             if i < 0 orelse i >= Array.length arr then err "index out of range"
             else (Array.update (arr, i, v); ok VVoid)
           end handle Overflow => err "index out of range")
      | ("vector-set!", [VVec (_, false), _, _]) => err "cannot mutate immutable literal vector"

      (* Bytevectors *)
      | ("make-bytevector", [VInt k]) =>
          (let val n = IntInf.toInt k in
             if n < 0 then err "negative length"
             else ok (VBytes (Word8Array.array (n, 0w0), true))
           end handle Overflow => err "length out of range")
      | ("make-bytevector", [VInt k, VInt fill]) =>
          (let
             val n = IntInf.toInt k
             val b = IntInf.toInt fill
           in
             if n < 0 then err "negative length"
             else if b < ~128 orelse b > 255 then err "byte fill out of range"
             else ok (VBytes (Word8Array.array (n, Word8.fromInt b), true))
           end handle Overflow => err "length out of range")
      | ("bytevector-length", [VBytes (arr, _)]) =>
          ok (VInt (IntInf.fromInt (Word8Array.length arr)))
      | ("bytevector-u8-ref", [VBytes (arr, _), VInt idx]) =>
          (let val i = IntInf.toInt idx in
             if i < 0 orelse i >= Word8Array.length arr then err "index out of range"
             else ok (VInt (IntInf.fromInt (Word8.toInt (Word8Array.sub (arr, i)))))
           end handle Overflow => err "index out of range")
      | ("bytevector-u8-set!", [VBytes (arr, true), VInt idx, VInt b]) =>
          (let
             val i = IntInf.toInt idx
             val byteVal = IntInf.toInt b
           in
             if i < 0 orelse i >= Word8Array.length arr then err "index out of range"
             else if byteVal < 0 orelse byteVal > 255 then err "byte out of range 0..255"
             else (Word8Array.update (arr, i, Word8.fromInt byteVal); ok VVoid)
           end handle Overflow => err "index out of range")
      | ("bytevector-u8-set!", [VBytes (_, false), _, _]) =>
          err "cannot mutate immutable literal bytevector"

      (* Ports & I/O *)
      | ("eof-object", []) => ok VEof
      | ("port?", [VOpaque (EPort _)]) => ok (VBool true)
      | ("port?", [_]) => ok (VBool false)
      | ("input-port?", [VOpaque (EPort {dir = PortIn, ...})]) => ok (VBool true)
      | ("input-port?", [_]) => ok (VBool false)
      | ("output-port?", [VOpaque (EPort {dir = PortOut, ...})]) => ok (VBool true)
      | ("output-port?", [_]) => ok (VBool false)
      | ("input-port-open?", [VOpaque (EPort {dir, closed, ...})]) =>
          ok (VBool (dir = PortIn andalso not (!closed)))
      | ("input-port-open?", _) => err "expected port"
      | ("output-port-open?", [VOpaque (EPort {dir, closed, ...})]) =>
          ok (VBool (dir = PortOut andalso not (!closed)))
      | ("output-port-open?", _) => err "expected port"
      | ("current-input-port", []) => ok (!(#curInPort vm))
      | ("current-output-port", []) => ok (!(#curOutPort vm))
      | ("current-error-port", []) => ok (!(#curErrPort vm))
      | ("%set-current-input-port!", [p as VOpaque (EPort {dir = PortIn, ...})]) =>
          (#curInPort vm := p; ok VVoid)
      | ("%set-current-input-port!", _) => err "expected input port"
      | ("%set-current-output-port!", [p as VOpaque (EPort {dir = PortOut, ...})]) =>
          (#curOutPort vm := p; ok VVoid)
      | ("%set-current-output-port!", _) => err "expected output port"
      | ("open-input-file", [VStr (arr, _)]) =>
          let val path = Utf8.implode (Array.foldr op:: [] arr) in
            (let val strm = TextIO.openIn path in
               ok (VOpaque (EPort {id = allocUid (), dir = PortIn, closed = ref false,
                                   peeked = ref NONE, kind = PkFileIn strm}))
             end handle IO.Io {name = fnm, ...} => err ("cannot open input file: " ^ fnm))
          end
      | ("open-input-file", _) => err "expected filename string"
      | ("open-output-file", [VStr (arr, _)]) =>
          let val path = Utf8.implode (Array.foldr op:: [] arr) in
            (let val strm = TextIO.openOut path in
               ok (VOpaque (EPort {id = allocUid (), dir = PortOut, closed = ref false,
                                   peeked = ref NONE, kind = PkFileOut strm}))
             end handle IO.Io {name = fnm, ...} => err ("cannot open output file: " ^ fnm))
          end
      | ("open-output-file", _) => err "expected filename string"
      | ("close-input-port", [VOpaque (EPort {dir = PortIn, closed, kind, ...})]) =>
          (if !closed then ()
           else (
             closed := true;
             case kind of
               PkFileIn strm => (TextIO.closeIn strm handle IO.Io _ => ())
             | PkBinFileIn strm => (BinIO.closeIn strm handle IO.Io _ => ())
             | _ => ()
           );
           ok VVoid)
      | ("close-input-port", _) => err "expected input port"
      | ("close-output-port", [VOpaque (EPort {dir = PortOut, closed, kind, ...})]) =>
          (if !closed then ()
           else (
             closed := true;
             case kind of
               PkFileOut strm => (TextIO.closeOut strm handle IO.Io _ => ())
             | PkBinFileOut strm => (BinIO.closeOut strm handle IO.Io _ => ())
             | _ => ()
           );
           ok VVoid)
      | ("close-output-port", _) => err "expected output port"
      | ("close-port", [VOpaque (EPort {closed, kind, ...})]) =>
          (if !closed then ()
           else (
             closed := true;
             case kind of
               PkFileIn strm => (TextIO.closeIn strm handle IO.Io _ => ())
             | PkFileOut strm => (TextIO.closeOut strm handle IO.Io _ => ())
             | PkBinFileIn strm => (BinIO.closeIn strm handle IO.Io _ => ())
             | PkBinFileOut strm => (BinIO.closeOut strm handle IO.Io _ => ())
             | _ => ()
           );
           ok VVoid)
      | ("close-port", _) => err "expected port"
      | ("open-input-string", [VStr (arr, _)]) =>
          let val s = Utf8.implode (Array.foldr op:: [] arr) in
            ok (VOpaque (EPort {id = allocUid (), dir = PortIn, closed = ref false,
                                peeked = ref NONE, kind = PkStrIn {data = s, pos = ref 0}}))
          end
      | ("open-input-string", _) => err "expected string"
      | ("open-output-string", []) =>
          ok (VOpaque (EPort {id = allocUid (), dir = PortOut, closed = ref false,
                              peeked = ref NONE, kind = PkStrOut (CharBuf.new 32)}))
      | ("get-output-string", [VOpaque (EPort {kind = PkStrOut buf, ...})]) =>
          ok (VStr (Array.fromList (Utf8.explode (CharBuf.contents buf)), true))
      | ("get-output-string", _) => err "expected string output port"
      | ("read-char", []) => evalPrimOp (vm, "read-char", [!(#curInPort vm)])
      | ("read-char", [VOpaque (EPort p)]) =>
          ((case portReadChar p of
              NONE => ok VEof
            | SOME cp => ok (VChar cp))
           handle Fail m => err m | IO.Io _ => err "read error")
      | ("read-char", _) => err "expected input port"
      | ("peek-char", []) => evalPrimOp (vm, "peek-char", [!(#curInPort vm)])
      | ("peek-char", [VOpaque (EPort p)]) =>
          ((case portPeekChar p of
              NONE => ok VEof
            | SOME cp => ok (VChar cp))
           handle Fail m => err m | IO.Io _ => err "read error")
      | ("peek-char", _) => err "expected input port"
      | ("char-ready?", []) => evalPrimOp (vm, "char-ready?", [!(#curInPort vm)])
      | ("char-ready?", [VOpaque (EPort p)]) =>
          (ok (VBool (portCharReady p))
           handle Fail m => err m | IO.Io _ => err "read error")
      | ("char-ready?", _) => err "expected input port"
      | ("read", []) => evalPrimOp (vm, "read", [!(#curInPort vm)])
      | ("read", [VOpaque (EPort p)]) =>
          (ok (portReadDatum p)
           handle Fail m => err m | IO.Io _ => err "read error")
      | ("read", _) => err "expected input port"
      | ("write-char", [v]) => evalPrimOp (vm, "write-char", [v, !(#curOutPort vm)])
      | ("write-char", [VChar c, VOpaque (EPort p)]) =>
          if not (Utf8.isScalar c) then err "invalid character"
          else ((portWriteStr (vm, p, Utf8.encode c); ok VVoid)
                handle Fail m => err m | IO.Io _ => err "write error")
      | ("write-char", _) => err "expected character and output port"
      | ("newline", []) => evalPrimOp (vm, "newline", [!(#curOutPort vm)])
      | ("newline", [VOpaque (EPort p)]) =>
          ((portWriteStr (vm, p, "\n"); ok VVoid)
           handle Fail m => err m | IO.Io _ => err "write error")
      | ("newline", _) => err "expected output port"
      | ("flush-output-port", []) => evalPrimOp (vm, "flush-output-port", [!(#curOutPort vm)])
      | ("flush-output-port", [VOpaque (EPort p)]) =>
          ((portFlush p; ok VVoid)
           handle Fail m => err m | IO.Io _ => err "flush error")
      | ("flush-output-port", _) => err "expected output port"
      | ("write", [v]) => evalPrimOp (vm, "write", [v, !(#curOutPort vm)])
      | ("write", [v, VOpaque (EPort p)]) =>
          ((portWriteStr (vm, p, formatSchemeValue (ModeWrite, v)); ok VVoid)
           handle Fail m => err m | IO.Io _ => err "write error")
      | ("write", _) => err "expected value and output port"
      | ("write-shared", [v]) => evalPrimOp (vm, "write-shared", [v, !(#curOutPort vm)])
      | ("write-shared", [v, VOpaque (EPort p)]) =>
          ((portWriteStr (vm, p, formatSchemeValue (ModeWriteShared, v)); ok VVoid)
           handle Fail m => err m | IO.Io _ => err "write error")
      | ("write-shared", _) => err "expected value and output port"
      | ("write-simple", [v]) => evalPrimOp (vm, "write-simple", [v, !(#curOutPort vm)])
      | ("write-simple", [v, VOpaque (EPort p)]) =>
          ((portWriteStr (vm, p, formatSchemeValue (ModeWriteSimple, v)); ok VVoid)
           handle Fail m => err m | IO.Io _ => err "write error")
      | ("write-simple", _) => err "expected value and output port"
      | ("display", [v]) => evalPrimOp (vm, "display", [v, !(#curOutPort vm)])
      | ("display", [v, VOpaque (EPort p)]) =>
          ((portWriteStr (vm, p, formatSchemeValue (ModeDisplay, v)); ok VVoid)
           handle Fail m => err m | IO.Io _ => err "write error")
      | ("display", _) => err "expected value and output port"
      | ("%transcript-on", [VStr (arr, _)]) =>
          let val path = Utf8.implode (Array.foldr op:: [] arr) in
            (((case !(#transcript vm) of
                 SOME old => (TextIO.closeOut old handle IO.Io _ => ())
               | NONE => ());
              #transcript vm := SOME (TextIO.openOut path);
              ok VVoid)
             handle IO.Io {name = fnm, ...} => err ("cannot open transcript file: " ^ fnm))
          end
      | ("%transcript-on", _) => err "expected filename string"
      | ("%transcript-off", []) =>
          ((case !(#transcript vm) of
              SOME old => (TextIO.closeOut old handle IO.Io _ => ())
            | NONE => ());
           #transcript vm := NONE;
           ok VVoid)
      | ("binary-port?", [VOpaque (EPort {kind, ...})]) => ok (VBool (isBinaryPortKind kind))
      | ("binary-port?", [_]) => ok (VBool false)
      | ("textual-port?", [VOpaque (EPort {kind, ...})]) => ok (VBool (not (isBinaryPortKind kind)))
      | ("textual-port?", [_]) => ok (VBool false)
      | ("open-binary-input-file", [VStr (arr, _)]) =>
          let val path = Utf8.implode (Array.foldr op:: [] arr) in
            ((let val strm = BinIO.openIn path in
                ok (VOpaque (EPort {id = allocUid (), dir = PortIn, closed = ref false,
                                    peeked = ref NONE, kind = PkBinFileIn strm}))
              end) handle IO.Io {name = fnm, ...} => err ("cannot open binary input file: " ^ fnm))
          end
      | ("open-binary-input-file", _) => err "expected filename string"
      | ("open-binary-output-file", [VStr (arr, _)]) =>
          let val path = Utf8.implode (Array.foldr op:: [] arr) in
            ((let val strm = BinIO.openOut path in
                ok (VOpaque (EPort {id = allocUid (), dir = PortOut, closed = ref false,
                                    peeked = ref NONE, kind = PkBinFileOut strm}))
              end) handle IO.Io {name = fnm, ...} => err ("cannot open binary output file: " ^ fnm))
          end
      | ("open-binary-output-file", _) => err "expected filename string"
      | ("read-u8", []) => evalPrimOp (vm, "read-u8", [!(#curInPort vm)])
      | ("read-u8", [VOpaque (EPort p)]) =>
          ((case binPortReadU8 p of
              NONE => ok VEof
            | SOME b => ok (VInt (IntInf.fromInt b)))
           handle Fail m => err m | IO.Io _ => err "binary read error")
      | ("read-u8", _) => err "expected binary input port"
      | ("peek-u8", []) => evalPrimOp (vm, "peek-u8", [!(#curInPort vm)])
      | ("peek-u8", [VOpaque (EPort p)]) =>
          ((case binPortPeekU8 p of
              NONE => ok VEof
            | SOME b => ok (VInt (IntInf.fromInt b)))
           handle Fail m => err m | IO.Io _ => err "binary read error")
      | ("peek-u8", _) => err "expected binary input port"
      | ("u8-ready?", []) => evalPrimOp (vm, "u8-ready?", [!(#curInPort vm)])
      | ("u8-ready?", [VOpaque (EPort p)]) =>
          (ok (VBool (binPortU8Ready p))
           handle Fail m => err m | IO.Io _ => err "binary read error")
      | ("u8-ready?", _) => err "expected binary input port"
      | ("write-u8", [v]) => evalPrimOp (vm, "write-u8", [v, !(#curOutPort vm)])
      | ("write-u8", [VInt b, VOpaque (EPort p)]) =>
          (let val bi = IntInf.toInt b in
             if bi < 0 orelse bi > 255 then err "byte out of range"
             else ((binPortWriteU8 (p, bi); ok VVoid)
                   handle Fail m => err m | IO.Io _ => err "binary write error")
           end handle Overflow => err "byte out of range")
      | ("write-u8", _) => err "expected byte and binary output port"

      (* Time, Filesystem, Process & Environment *)
      | ("current-jiffy", []) =>
          ok (VInt (IntInf.fromLarge (Time.toNanoseconds (Runtime.clock ()))))
      | ("jiffies-per-second", []) =>
          ok (VInt (IntInf.fromInt 1000000000))
      | ("current-second", []) =>
          ok (VFlo (Time.toReal (Time.now ())))
      | ("command-line", []) =>
          let
            fun mkStr s = VStr (Array.fromList (Utf8.explode s), false)
          in
            ok (smlToList (List.map mkStr (CommandLine.name () :: CommandLine.arguments ())))
          end
      | ("file-exists?", [VStr (arr, _)]) =>
          let val path = Utf8.implode (Array.foldr op:: [] arr) in
            ok (VBool ((OS.FileSys.access (path, [])) handle OS.SysErr _ => false))
          end
      | ("file-exists?", _) => err "expected filename string"
      | ("delete-file", [VStr (arr, _)]) =>
          let val path = Utf8.implode (Array.foldr op:: [] arr) in
            ((OS.FileSys.remove path; ok VVoid)
             handle OS.SysErr (msg, _) => err ("cannot delete file: " ^ msg))
          end
      | ("delete-file", _) => err "expected filename string"
      | ("get-environment-variable", [VStr (arr, _)]) =>
          let val name = Utf8.implode (Array.foldr op:: [] arr) in
            case OS.Process.getEnv name of
              SOME v => ok (VStr (Array.fromList (Utf8.explode v), false))
            | NONE => ok (VBool false)
          end
      | ("get-environment-variable", _) => err "expected string"
      | ("get-environment-variables", []) =>
          let
            fun mkStr s = VStr (Array.fromList (Utf8.explode s), false)
            fun splitEnv s =
              let
                val n = String.size s
                fun findEq i =
                  if i >= n then (s, "")
                  else if String.sub (s, i) = #"=" then
                    (String.substring (s, 0, i), String.substring (s, i + 1, n - i - 1))
                  else findEq (i + 1)
                val (k, v) = findEq 0
              in
                VPair (ref (mkStr k), ref (mkStr v), true)
              end
          in
            ok (smlToList (List.map splitEnv (Posix.ProcEnv.environ ())))
          end
      | ("exit", argsList) =>
          if List.length argsList > 1 then err "expected 0 or 1 argument"
          else
            let
              fun tryFlush (VOpaque (EPort p)) = ((portFlush p) handle Fail _ => () | IO.Io _ => ())
                | tryFlush _ = ()
              val () = (
                tryFlush (!(#curOutPort vm));
                tryFlush (!(#curErrPort vm));
                (case !(#transcript vm) of
                   SOME tr => (TextIO.flushOut tr handle IO.Io _ => ())
                 | NONE => ());
                (TextIO.flushOut TextIO.stdOut handle IO.Io _ => ());
                (TextIO.flushOut TextIO.stdErr handle IO.Io _ => ())
              )
            in
              case argsList of
                [VBool false] => OS.Process.exit OS.Process.failure
              | [VInt z] =>
                  if IntInf.compare (z, IntInf.fromInt 0) = EQUAL then
                    OS.Process.exit OS.Process.success
                  else if IntInf.compare (z, IntInf.fromInt 1) = EQUAL then
                    OS.Process.exit OS.Process.failure
                  else
                    let
                      val code = IntInf.toInt (IntInf.mod (z, IntInf.fromInt 256))
                    in
                      (Posix.Process.exit (Word8.fromInt code))
                      handle _ => OS.Process.exit OS.Process.failure
                    end
              | _ => OS.Process.exit OS.Process.success
            end
      | ("emergency-exit", argsList) =>
          if List.length argsList > 1 then err "expected 0 or 1 argument"
          else
            (case argsList of
               [VBool false] => OS.Process.terminate OS.Process.failure
             | [VInt z] =>
                 if IntInf.compare (z, IntInf.fromInt 0) = EQUAL then
                   OS.Process.terminate OS.Process.success
                 else if IntInf.compare (z, IntInf.fromInt 1) = EQUAL then
                   OS.Process.terminate OS.Process.failure
                 else
                   let
                     val code = IntInf.toInt (IntInf.mod (z, IntInf.fromInt 256))
                   in
                     (Posix.Process.exit (Word8.fromInt code))
                     handle _ => OS.Process.terminate OS.Process.failure
                   end
             | _ => OS.Process.terminate OS.Process.success)

      | _ => err ("unsupported primitive call with " ^ Int.toString (List.length args) ^ " arg(s)")
    end

  (* ---- CPS evaluator ---- *)

  fun isTruthy (VBool false) = false
    | isTruthy _ = true

  fun recordTailCall (vm : vm, name : string, span : C.span, argc : int) : unit =
    let
      val pos = !(#tailRingPos vm)
      val cnt = !(#tailRingCount vm)
    in
      Array.update (#tailRing vm, pos, {name = name, span = span, argc = argc});
      #tailRingPos vm := (pos + 1) mod tailRingCap;
      if cnt < tailRingCap then #tailRingCount vm := cnt + 1 else ()
    end

  fun procName (VProc (PClosure {name = SOME nm, ...})) = nm
    | procName (VProc (PClosure {id, name = NONE, ...})) = "<lambda#" ^ Int.toString id ^ ">"
    | procName (VProc (PPrim (_, nm))) = nm
    | procName (VCont _) = "<continuation>"
    | procName _ = "<proc>"

  fun singleVal (vm : vm, v : value, k : value -> outcome, span : C.span) : outcome =
    case v of
      VMulti vec =>
        raiseExn (vm, makeErrorVal ("expected 1 value, got " ^ Int.toString (Vector.length vec), []),
                  false, k, span)
    | _ => k v

  and doWind (vm : vm, target : winder_frame list, span : C.span, doneK : unit -> outcome) : outcome =
    let
      val hooks = #hooks vm
      val curr = #getWinders hooks ()

      fun winderId (Winder {id, ...}) = id

      fun findCommonLen (xs : winder_frame list, ys : winder_frame list) : int =
        let
          val rx = List.rev xs
          val ry = List.rev ys
          fun loop (a :: ra, b :: rb, acc) =
                if winderId a = winderId b then loop (ra, rb, acc + 1) else acc
            | loop (_, _, acc) = acc
        in
          loop (rx, ry, 0)
        end

      val commonLen = findCommonLen (curr, target)
      val exitCount = List.length curr - commonLen
      val enterCount = List.length target - commonLen
    in
      if exitCount > 0 then
        case curr of
          (Winder {afterFn, ...}) :: rest => (
            #setWinders hooks rest;
            applyProc (vm, afterFn, [], fn _ => doWind (vm, target, span, doneK), span, false)
          )
        | [] => doneK ()
      else if enterCount > 0 then
        let
          val nextEnter = List.nth (target, enterCount - 1)
          val Winder {beforeFn, ...} = nextEnter
        in
          applyProc (vm, beforeFn, [], fn _ => (
            #setWinders hooks (nextEnter :: #getWinders hooks ());
            doWind (vm, target, span, doneK)
          ), span, false)
        end
      else
        doneK ()
    end

  and raiseExn (vm : vm, exVal : value, continuable : bool, k : value -> outcome, span : C.span) : outcome =
    let
      val () =
        case #onRaise (!(#debug vm)) of
          SOME f => f (exVal, span)
        | NONE => ()
      val hooks = #hooks vm
    in
      case #getHandlers hooks () of
        [] => Uncaught exVal
      | h :: rest => (
          #setHandlers hooks rest;
          applyProc (vm, h, [exVal], fn res =>
            if continuable then (
              #setHandlers hooks (h :: rest);
              k res
            ) else
              raiseExn (vm, makeErrorVal ("non-continuable exception handler returned", [exVal]),
                        false, k, span),
            span, false)
        )
    end

  and applyProc (vm : vm, fnVal : value, args : value list, k : value -> outcome, span : C.span, isTail : bool) : outcome =
    let
      val argc = List.length args
      val () = if isTail then recordTailCall (vm, procName fnVal, span, argc) else ()
      val k' =
        if !(#hasDebug vm) then
          let
            val d = !(#debug vm)
            val nm = procName fnVal
          in
            if isTail then
              (case #onTailCall d of SOME f => f (nm, span, args) | NONE => ())
            else
              (case #onCall d of SOME f => f (nm, span, args) | NONE => ());
            if isTail then k
            else
              case #onReturn d of
                SOME f => (fn v => (f (nm, span, v); k v))
              | NONE => k
          end
        else k
    in
      case fnVal of
        VProc (PClosure {clauses, env, ...}) =>
          let
            fun matchClause [] =
                  raiseExn (vm, makeErrorVal ("arity mismatch: got " ^ Int.toString argc ^ " arg(s)", []),
                            false, k', span)
              | matchClause ((ar, ps, body) :: rest) =
                  if C.arityAccepts (ar, argc) then
                    let
                      val mutSet = !(#assignedVars vm)
                      fun wrapParam (p, a) =
                        if IntSet.member (mutSet, p) then VOpaque (EVarSlot (ref a))
                        else a
                      fun bindParams (C.Fixed _, p :: prest, a :: arest, m) =
                            bindParams (ar, prest, arest, IntMap.insert (m, p, wrapParam (p, a)))
                        | bindParams (C.Fixed _, [], [], m) = m
                        | bindParams (C.AtLeast n, p :: prest, arest, m) =
                            if n > 0 then
                              (case arest of
                                 a :: restArgs =>
                                   bindParams (C.AtLeast (n - 1), prest, restArgs,
                                               IntMap.insert (m, p, wrapParam (p, a)))
                               | [] => m)
                            else
                              IntMap.insert (m, p, wrapParam (p, smlToList arest))
                        | bindParams (_, _, _, m) = m
                      val env' = bindParams (ar, ps, args, env)
                      val k'' =
                        if !(#hasDebug vm) then
                          (case !(#frameHook vm) of
                             SOME fh =>
                               (case fh {name = procName fnVal,
                                         span = span,
                                         isTail = isTail,
                                         args = args,
                                         paramStamps = ps,
                                         env = env'} of
                                  SOME onRet => (fn v => (onRet v; k' v))
                                | NONE => k')
                           | NONE => k')
                        else k'
                    in
                      eval (vm, env', body, true, k'')
                    end
                  else
                    matchClause rest
          in
            matchClause clauses
          end
      | VProc (PPrim (_, nm)) =>
          if nm = "apply" orelse nm = "$apply" then
            applyTailUnpack (vm, args, k', span, isTail)
          else
            let
              val k'' =
                if !(#hasDebug vm) then
                  (case !(#frameHook vm) of
                     SOME fh =>
                       (case fh {name = nm,
                                 span = span,
                                 isTail = isTail,
                                 args = args,
                                 paramStamps = [],
                                 env = IntMap.empty} of
                          SOME onRet => (fn v => (onRet v; k' v))
                        | NONE => k')
                   | NONE => k')
                else k'
            in
              case evalPrimOp (vm, nm, args) of
                PrimVal v => k'' v
              | PrimRaise ex => raiseExn (vm, ex, false, k'', span)
            end
      | VCont _ =>
          let
            val argVal =
              case args of
                [v] => v
              | [] => VMulti (Vector.fromList [])
              | vs => VMulti (Vector.fromList vs)
          in
            case #invokeCont (#hooks vm) (fnVal, argVal) of
              SOME out => out
            | NONE =>
                (case fnVal of
                   VCont (KReified {k = targetK, winders, handlers, params, ...}) =>
                     doWind (vm, winders, span, fn () => (
                       #setHandlers (#hooks vm) handlers;
                       #setParams (#hooks vm) params;
                       targetK argVal
                     ))
                 | _ => raiseExn (vm, makeErrorVal ("invalid continuation", []), false, k', span))
          end
      | VOpaque _ =>
          (case #applyOpaque vm of
             SOME f =>
               (case f (fnVal, args, k', span) of
                  SOME out => out
                | NONE => raiseExn (vm, makeErrorVal ("application of non-procedure", [fnVal]), false, k', span))
           | NONE => raiseExn (vm, makeErrorVal ("application of non-procedure", [fnVal]), false, k', span))
      | _ =>
          raiseExn (vm, makeErrorVal ("application of non-procedure", [fnVal]), false, k', span)
    end

  and applyTailUnpack (vm : vm, args : value list, k : value -> outcome, span : C.span, isTail : bool) : outcome =
    case args of
      proc :: rest =>
        let
          fun splitLast [last] = ([], last)
            | splitLast (x :: xs) =
                let val (mid, last) = splitLast xs in (x :: mid, last) end
            | splitLast [] = ([], VNull)
          val (prefix, lastList) = splitLast rest
        in
          case listToSml lastList of
            SOME tailArgs => applyProc (vm, proc, prefix @ tailArgs, k, span, isTail)
          | NONE => raiseExn (vm, makeErrorVal ("apply: final argument must be a proper list", [lastList]),
                              false, k, span)
        end
    | [] => raiseExn (vm, makeErrorVal ("apply: expected procedure and argument list", []), false, k, span)

  and evalList (vm : vm, env : value IntMap.map, es : C.core_exp list, k : value list -> outcome, span : C.span) : outcome =
    case es of
      [] => k []
    | e :: rest =>
        eval (vm, env, e, false, fn v =>
          singleVal (vm, v, fn sv =>
            evalList (vm, env, rest, fn vs => k (sv :: vs), span), span))

  and eval (vm : vm, env : value IntMap.map, exp : C.core_exp, isTail : bool, k : value -> outcome) : outcome =
    let
      val stepNum = !(#stepsTaken vm) + 1
      val () = #stepsTaken vm := stepNum
      val overBudget =
        if #hasBudget vm then
          case #stepLimit vm of
            SOME lim => stepNum > lim
          | NONE => false
        else false
    in
      if overBudget then StepLimit
      else
        let
          val () =
            if !(#hasInterruptPoll vm) andalso stepNum mod 256 = 0 then
              case !(#interruptPollHook vm) of
                SOME poll => poll ()
              | NONE => ()
            else ()
          val () =
            if !(#hasDebug vm) then
              let
                val () =
                  case #onStep (!(#debug vm)) of
                    SOME f => f exp
                  | NONE => ()
              in
                case !(#stepEnvHook vm) of
                  SOME f => f (exp, env)
                | NONE => ()
              end
            else ()
        in
          case exp of
            C.Lit d => k (constToValue d)
          | C.Var v =>
              (case IntMap.find (env, v) of
                 SOME (VOpaque (EVarSlot r)) => k (!r)
               | SOME (VOpaque (ERecSlot (stamp, r))) =>
                   (case !r of
                      VUninit =>
                        raiseExn (vm, makeErrorVal ("attempt to reference uninitialized letrec* variable v" ^ Int.toString stamp, []),
                                  false, k, C.noSpan)
                    | vVal => k vVal)
               | SOME valFound => k valFound
               | NONE => raiseExn (vm, makeErrorVal ("unbound lexical variable stamp " ^ Int.toString v, []),
                                   false, k, C.noSpan))
          | C.Global (lib, slot) =>
              (case StringTable.find (#globals vm, globalKey (lib, slot)) of
                 SOME VUninit =>
                   raiseExn (vm, makeErrorVal ("uninitialized global " ^ C.libRefToString lib ^ " #" ^ Int.toString slot, []),
                             false, k, C.noSpan)
               | SOME v => k v
               | NONE =>
                   raiseExn (vm, makeErrorVal ("unbound global " ^ C.libRefToString lib ^ " #" ^ Int.toString slot, []),
                             false, k, C.noSpan))
          | C.SetVar (v, rhs) =>
              eval (vm, env, rhs, false, fn rv =>
                singleVal (vm, rv, fn sv =>
                  (case IntMap.find (env, v) of
                     SOME (VOpaque (EVarSlot r)) => (r := sv; k VVoid)
                   | SOME (VOpaque (ERecSlot (stamp, r))) =>
                       (case !r of
                          VUninit =>
                            raiseExn (vm, makeErrorVal ("attempt to assign uninitialized letrec* variable v" ^ Int.toString stamp, []),
                                      false, k, C.noSpan)
                        | _ => (r := sv; k VVoid))
                   | SOME _ =>
                       raiseExn (vm, makeErrorVal ("set-var on immutable variable stamp " ^ Int.toString v, []),
                                 false, k, C.noSpan)
                   | NONE =>
                       raiseExn (vm, makeErrorVal ("unbound set-var stamp " ^ Int.toString v, []),
                                 false, k, C.noSpan)),
                  C.noSpan))
          | C.SetGlobal (lib, slot, rhs) =>
              eval (vm, env, rhs, false, fn rv =>
                singleVal (vm, rv, fn sv => (
                  StringTable.insert (#globals vm, globalKey (lib, slot), sv);
                  k VVoid
                ), C.noSpan))
          | C.Lam {id, name, clauses, span} =>
              k (VProc (PClosure {
                id = id,
                uid = allocUid (),
                name = name,
                clauses = clauses,
                env = env,
                span = span
              }))
          | C.App (fExp, argExps, span) =>
              eval (vm, env, fExp, false, fn fv =>
                singleVal (vm, fv, fn f =>
                  evalList (vm, env, argExps, fn argVals =>
                    applyProc (vm, f, argVals, k, span, isTail), span), span))
          | C.If (cExp, tExp, eExp) =>
              eval (vm, env, cExp, false, fn cv =>
                singleVal (vm, cv, fn c =>
                  if isTruthy c then eval (vm, env, tExp, isTail, k)
                  else eval (vm, env, eExp, isTail, k), C.noSpan))
          | C.Begin [] => k VVoid
          | C.Begin [e] => eval (vm, env, e, isTail, k)
          | C.Begin (e :: rest) =>
              eval (vm, env, e, false, fn _ => eval (vm, env, C.Begin rest, isTail, k))
          | C.Let (bs, body) =>
              let
                val mutSet = !(#assignedVars vm)
                fun bindLoop ([], accEnv) = eval (vm, accEnv, body, isTail, k)
                  | bindLoop ((v, rhs) :: rest, accEnv) =
                      eval (vm, env, rhs, false, fn rv =>
                        singleVal (vm, rv, fn sv =>
                          let
                            val boundVal =
                              if IntSet.member (mutSet, v) then VOpaque (EVarSlot (ref sv))
                              else sv
                          in
                            bindLoop (rest, IntMap.insert (accEnv, v, boundVal))
                          end, C.noSpan))
              in
                bindLoop (bs, env)
              end
          | C.LetrecStar (bs, body) =>
              let
                val slots = List.map (fn (v, rhs) => (v, rhs, ref VUninit)) bs
                val env' =
                  List.foldl (fn ((v, _, r), m) => IntMap.insert (m, v, VOpaque (ERecSlot (v, r))))
                             env slots
                fun initLoop [] = eval (vm, env', body, isTail, k)
                  | initLoop ((_, rhs, r) :: rest) =
                      eval (vm, env', rhs, false, fn rv =>
                        singleVal (vm, rv, fn sv => (
                          r := sv;
                          initLoop rest
                        ), C.noSpan))
              in
                initLoop slots
              end
          | C.PrimOp (nm, argExps, span) =>
              evalList (vm, env, argExps, fn argVals =>
                if nm = "apply" orelse nm = "$apply" then
                  applyTailUnpack (vm, argVals, k, span, isTail)
                else
                  (case evalPrimOp (vm, nm, argVals) of
                     PrimVal v => k v
                   | PrimRaise ex => raiseExn (vm, ex, false, k, span)), span)
          | C.CallCC (fExp, span) =>
              eval (vm, env, fExp, false, fn fv =>
                singleVal (vm, fv, fn f =>
                  let
                    val hooks = #hooks vm
                    val cont = #reifyCont hooks {
                      k = k,
                      winders = #getWinders hooks (),
                      handlers = #getHandlers hooks (),
                      params = #getParams hooks ()
                    }
                  in
                    applyProc (vm, f, [cont], k, span, isTail)
                  end, span))
          | C.Values [] => k (VMulti (Vector.fromList []))
          | C.Values [e] =>
              eval (vm, env, e, false, fn v => singleVal (vm, v, k, C.noSpan))
          | C.Values es =>
              evalList (vm, env, es, fn vs => k (VMulti (Vector.fromList vs)), C.noSpan)
          | C.CallWithValues (prodExp, consExp, span) =>
              eval (vm, env, prodExp, false, fn pv =>
                singleVal (vm, pv, fn prod =>
                  eval (vm, env, consExp, false, fn cv =>
                    singleVal (vm, cv, fn cons =>
                      applyProc (vm, prod, [], fn res =>
                        let
                          val argVals =
                            case res of
                              VMulti vec => Vector.foldr op:: [] vec
                            | v => [v]
                        in
                          applyProc (vm, cons, argVals, k, span, isTail)
                        end, span, false), span)), span))
          | C.DynamicWind (bExp, tExp, aExp, span) =>
              eval (vm, env, bExp, false, fn bv =>
                singleVal (vm, bv, fn beforeFn =>
                  eval (vm, env, tExp, false, fn tv =>
                    singleVal (vm, tv, fn thunkFn =>
                      eval (vm, env, aExp, false, fn av =>
                        singleVal (vm, av, fn afterFn =>
                          let
                            val hooks = #hooks vm
                            val w = Winder {id = allocUid (), beforeFn = beforeFn, afterFn = afterFn}
                          in
                            applyProc (vm, beforeFn, [], fn _ => (
                              #setWinders hooks (w :: #getWinders hooks ());
                              applyProc (vm, thunkFn, [], fn res =>
                                let
                                  val cur = #getWinders hooks ()
                                  val popped =
                                    case cur of
                                      _ :: rest => rest
                                    | [] => []
                                in
                                  #setWinders hooks popped;
                                  applyProc (vm, afterFn, [], fn _ => k res, span, false)
                                end, span, false)
                            ), span, false)
                          end, span)), span)), span))
          | C.WithExnHandler (hExp, tExp, span) =>
              eval (vm, env, hExp, false, fn hv =>
                singleVal (vm, hv, fn hFn =>
                  eval (vm, env, tExp, false, fn tv =>
                    singleVal (vm, tv, fn tFn =>
                      let
                        val hooks = #hooks vm
                        val saved = #getHandlers hooks ()
                      in
                        #setHandlers hooks (hFn :: saved);
                        applyProc (vm, tFn, [], fn res => (
                          #setHandlers hooks saved;
                          k res
                        ), span, false)
                      end, span)), span))
          | C.Raise (exExp, span) =>
              eval (vm, env, exExp, false, fn ev =>
                singleVal (vm, ev, fn exVal =>
                  raiseExn (vm, exVal, false, k, span), span))
          | C.RaiseContinuable (exExp, span) =>
              eval (vm, env, exExp, false, fn ev =>
                singleVal (vm, ev, fn exVal =>
                  raiseExn (vm, exVal, true, k, span), span))
        end
    end

  (* ---- Lifecycle & public entry points ---- *)

  fun registerGlobals (table : value StringTable.table, gs : (C.lib_ref * int * string) list) : unit =
    List.app (fn (lib, slot, _) =>
      let val k = globalKey (lib, slot) in
        if StringTable.member (table, k) then ()
        else StringTable.insert (table, k, VUninit)
      end) gs

  fun createWithHooks (prog : C.program, cfg : config, hooks : runtime_hooks) : vm =
    let
      val globals = StringTable.create 32
      val () = registerGlobals (globals, #globals prog)
      val extraMap =
        List.foldl (fn ((nm, fnPrim), m) => StringMap.insert (m, nm, fnPrim))
                   StringMap.empty (#extraPrims cfg)
      val emptyEntry : tail_entry = {name = "", span = C.noSpan, argc = 0}
      val stdInP = VOpaque (EPort {id = allocUid (), dir = PortIn, closed = ref false, peeked = ref NONE, kind = PkStdIn})
      val stdOutP = VOpaque (EPort {id = allocUid (), dir = PortOut, closed = ref false, peeked = ref NONE, kind = PkStdOut})
      val stdErrP = VOpaque (EPort {id = allocUid (), dir = PortOut, closed = ref false, peeked = ref NONE, kind = PkStdErr})
    in
      {
        prog = ref prog,
        globals = globals,
        stepLimit = #steps cfg,
        hasBudget = Option.isSome (#steps cfg),
        stepsTaken = ref 0,
        debug = ref (#debug cfg),
        hasDebug = ref (debugEnabled (#debug cfg)),
        frameHook = ref NONE,
        stepEnvHook = ref NONE,
        interruptPollHook = ref NONE,
        hasInterruptPoll = ref false,
        opaqueProcHook = ref NONE,
        hooks = hooks,
        extraPrims = extraMap,
        applyOpaque = #applyOpaque cfg,
        tailRing = Array.array (tailRingCap, emptyEntry),
        tailRingPos = ref 0,
        tailRingCount = ref 0,
        assignedVars = ref (C.assignedVars (#init prog)),
        curInPort = ref stdInP,
        curOutPort = ref stdOutP,
        curErrPort = ref stdErrP,
        transcript = ref NONE
      }
    end

  fun create (prog : C.program, cfg : config) : vm =
    createWithHooks (prog, cfg, defaultRuntimeHooks ())

  fun runWithEnv (vm : vm, env : value IntMap.map, exp : C.core_exp) : outcome =
    let
      val () = #stepsTaken vm := 0
      val av = C.assignedVars exp
      val () = if IntSet.isEmpty av then () else #assignedVars vm := IntSet.union (!(#assignedVars vm), av)
    in
      eval (vm, env, exp, true, fn v => Done v)
    end

  fun run (vm : vm) : outcome =
    runWithEnv (vm, IntMap.empty, #init (!(#prog vm)))

  fun runProgram (prog : C.program, cfg : config) : outcome =
    run (create (prog, cfg))

  fun evalExp (vm : vm, exp : C.core_exp) : outcome =
    runWithEnv (vm, IntMap.empty, exp)

  fun evalWithEnv (vm : vm, binds : (int * value) list, exp : C.core_exp) : outcome =
    let
      val env = List.foldl (fn ((k, v), m) => IntMap.insert (m, k, v)) IntMap.empty binds
    in
      runWithEnv (vm, env, exp)
    end

  fun apply (vm : vm, proc : value, args : value list) : outcome =
    let
      val () = #stepsTaken vm := 0
    in
      applyProc (vm, proc, args, fn v => Done v, C.noSpan, true)
    end

  fun loadProgram (vm : vm, unitProg : C.program) : outcome = (
    registerGlobals (#globals vm, #globals unitProg);
    #prog vm := unitProg;
    runWithEnv (vm, IntMap.empty, #init unitProg)
  )

  fun getGlobal (vm : vm, lib : C.lib_ref, slot : int) : value option =
    case StringTable.find (#globals vm, globalKey (lib, slot)) of
      SOME VUninit => NONE
    | opt => opt

  fun setGlobal (vm : vm, lib : C.lib_ref, slot : int, v : value) : unit =
    StringTable.insert (#globals vm, globalKey (lib, slot), v)

  fun setDebugHooks (vm : vm, d : debug_hooks) : unit = (
    #debug vm := d;
    refreshHasDebug vm
  )

  fun setFrameHook (vm : vm, fh : (frame_info -> (value -> unit) option) option) : unit = (
    #frameHook vm := fh;
    refreshHasDebug vm
  )

  fun setStepEnvHook (vm : vm, sh : (C.core_exp * debug_env -> unit) option) : unit = (
    #stepEnvHook vm := sh;
    refreshHasDebug vm
  )

  fun debugEnvLookup (env : debug_env, stamp : int) : value option =
    IntMap.find (env, stamp)

  fun debugEnvBindings (env : debug_env) : (int * value) list =
    IntMap.listItemsi env

  fun setInterruptPollHook (vm : vm, ph : (unit -> unit) option) : unit = (
    #interruptPollHook vm := ph;
    #hasInterruptPoll vm := Option.isSome ph
  )

  fun setOpaqueProcHook (vm : vm, predOpt : (exn -> bool) option) : unit =
    #opaqueProcHook vm := predOpt

  fun hasExnHandlers (vm : vm) : bool =
    not (List.null (#getHandlers (#hooks vm) ()))

  fun unwrapDebugValue (v : value) : value =
    case v of
      VOpaque (EVarSlot r) => !r
    | VOpaque (ERecSlot (_, r)) => !r
    | _ => v

  fun tailTrace (vm : vm) : tail_entry list =
    let
      val cnt = !(#tailRingCount vm)
      val pos = !(#tailRingPos vm)
      val ring = #tailRing vm
      fun loop (i, acc) =
        if i >= cnt then List.rev acc
        else
          let val idx = (pos - 1 - i + tailRingCap) mod tailRingCap in
            loop (i + 1, Array.sub (ring, idx) :: acc)
          end
    in
      loop (0, [])
    end

  fun clearTailTrace (vm : vm) : unit = (
    #tailRingPos vm := 0;
    #tailRingCount vm := 0
  )

  fun stepsUsed (vm : vm) : int = !(#stepsTaken vm)
end

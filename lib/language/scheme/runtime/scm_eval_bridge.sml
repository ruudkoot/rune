(* On-demand runtime eval/load/environment bridge connecting `ScmSupport`
   dispatch hooks, `ScmControl` dynamic extent (`winders`, `handlers`,
   `params`, `ScmVal.Cont`), `ScmExpand` hygienic macro expansion, and
   CPS `ScmInterp` execution (docs/plans/language/scheme.md, D7 and M10).

   Area: Languages *)
signature SCM_EVAL_BRIDGE =
sig
  (* `install ()` binds `ScmSupport.evalCpsHook`, `ScmSupport.loadCpsHook`,
     `ScmSupport.envHook`, and `ScmSupport.interactionEnvHook` to the live
     expander + `ScmInterp` bridge wired to `ScmControl`. *)
  val install : unit -> unit

  (* `bridge_eval_proc ()` returns the Scheme `eval` procedure value. *)
  val bridge_eval_proc : unit -> ScmVal.scm_val

  (* `bridge_load_proc ()` returns the Scheme `load` procedure value. *)
  val bridge_load_proc : unit -> ScmVal.scm_val

  (* `bridge_environment_proc ()` returns the Scheme `environment` procedure value. *)
  val bridge_environment_proc : unit -> ScmVal.scm_val

  (* `bridge_interaction_environment_proc ()` returns the Scheme
     `interaction-environment` procedure value. *)
  val bridge_interaction_environment_proc : unit -> ScmVal.scm_val

  (* `bridge_scheme_report_environment_proc ()` returns the Scheme
     `scheme-report-environment` procedure value. *)
  val bridge_scheme_report_environment_proc : unit -> ScmVal.scm_val

  (* `bridge_null_environment_proc ()` returns the Scheme `null-environment`
     procedure value. *)
  val bridge_null_environment_proc : unit -> ScmVal.scm_val
end

(* Implements: SCM_EVAL_BRIDGE *)
structure ScmEvalBridge :> SCM_EVAL_BRIDGE =
struct
  structure V = ScmVal
  structure N = ScmNum
  structure E = ScmEqual
  structure C = ScmControl
  structure R = ScmRecords
  structure P = ScmPorts
  structure Pr = ScmPrims
  structure S = ScmSource
  structure D = ScmDialect
  structure Da = ScmDatum
  structure Rd = ScmReader
  structure Sc = ScmScopes
  structure Stx = ScmSyntaxObj
  structure Ex = ScmExpand
  structure Cr = ScmCore
  structure LR = ScmLetrec
  structure AC = ScmAssignConv
  structure CL = ScmCoreLint
  structure I = ScmInterp

  (* ---- Private opaque carriers & control-unwind exception ---- *)

  exception OpaqueScmVal of V.scm_val
  exception OpaqueParamCell of V.scm_val ref
  exception EContProbe
  exception ContCarry of V.cont_val
  exception BridgeEscaped
  exception DatumConvError of string

  val evalDynLib : Cr.lib_ref = {libPath = ["$eval"], name = "top"}
  val evalBootLib : Cr.lib_ref = {libPath = ["$eval_boot"], name = "rt"}

  datatype eval_env = EvalEnv of {
    cfg : D.config,
    expandEnv : Ex.env ref,
    vm : I.vm,
    topSlots : int StringMap.map ref,
    nextSlot : int ref,
    mutable : bool
  }

  exception EvalEnvExn of eval_env

  (* Active compiled continuation stack for nested compiled <-> eval frames. *)
  val topKStack : (V.scm_val -> unit) list ref = ref []

  fun pushTopK (k : V.scm_val -> unit) : unit =
    topKStack := k :: !topKStack

  fun popTopK () : unit =
    case !topKStack of
      _ :: rest => topKStack := rest
    | [] => ()

  fun peekTopK () : V.scm_val -> unit =
    case !topKStack of
      k :: _ => k
    | [] => (fn _ => ())

  fun withTopK (k : V.scm_val -> unit, f : unit -> 'a) : 'a =
    (pushTopK k;
     let val res = f () handle e => (popTopK (); raise e) in
       popTopK ();
       res
     end)

  val nextBridgeUid = ref 1
  fun allocBridgeUid () : int =
    let val u = !nextBridgeUid in
      nextBridgeUid := u + 1;
      u
    end

  (* ---- Helpers for extracting CPS continuations ---- *)

  fun extractK (V.Cont (V.ContVal (k, _, _, _))) : V.scm_val -> unit = k
    | extractK (V.Proc p) = (fn v => C.callProc1 (p, fn _ => (), v))
    | extractK _ = (fn _ => ())

  (* ---- ScmVal.scm_val <-> ScmDatum.datum ---- *)

  fun rnToLit (V.RFix n) = Da.LitExact (Da.ExInt (IntInf.fromInt n))
    | rnToLit (V.RBig z) = Da.LitExact (Da.ExInt z)
    | rnToLit (V.RRat q) =
        if Rational.isInt q then Da.LitExact (Da.ExInt (Rational.num q))
        else Da.LitExact (Da.ExRat (Rational.num q, Rational.den q))
    | rnToLit (V.RFlo r) = Da.LitInexact r

  fun valToDatum (v0 : V.scm_val) : Da.datum =
    let
      datatype ptr_key =
          PairPtr of V.scm_val ref
        | VecPtr of V.scm_val array

      fun ptrEq (PairPtr a, PairPtr b) = a = b
        | ptrEq (VecPtr a, VecPtr b) = a = b
        | ptrEq _ = false

      val seen : (ptr_key * int) list ref = ref []
      val counts : int IntMap.map ref = ref IntMap.empty
      val nextId = ref 0

      fun findKey k =
        case List.find (fn (pk, _) => ptrEq (pk, k)) (!seen) of
          SOME (_, id) => SOME id
        | NONE => NONE

      fun scan v =
        case v of
          V.Pair (ca, cd, _) =>
            let val k = PairPtr ca in
              case findKey k of
                SOME id =>
                  counts := IntMap.insert (!counts, id, Option.getOpt (IntMap.find (!counts, id), 1) + 1)
              | NONE =>
                  let val id = !nextId in
                    nextId := id + 1;
                    seen := (k, id) :: !seen;
                    counts := IntMap.insert (!counts, id, 1);
                    scan (!ca);
                    scan (!cd)
                  end
            end
        | V.Vec (arr, _) =>
            let val k = VecPtr arr in
              case findKey k of
                SOME id =>
                  counts := IntMap.insert (!counts, id, Option.getOpt (IntMap.find (!counts, id), 1) + 1)
              | NONE =>
                  let val id = !nextId in
                    nextId := id + 1;
                    seen := (k, id) :: !seen;
                    counts := IntMap.insert (!counts, id, 1);
                    Array.app scan arr
                  end
            end
        | _ => ()

      val () = scan v0
      val emitted : IntSet.set ref = ref IntSet.empty

      fun emit v =
        case v of
          V.Nil => Da.DNull
        | V.Bool b => Da.DBool b
        | V.Char c => Da.DChar c
        | V.Str (arr, _) => Da.DStr (V.strToUtf8 arr)
        | V.Sym (_, s) => Da.DSym s
        | V.Bytevec (arr, _) => Da.DBytevec (Word8Array.vector arr)
        | V.Fix n => Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt (IntInf.fromInt n))))
        | V.Big z => Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt z)))
        | V.Rat q =>
            if Rational.isInt q then
              Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt (Rational.num q))))
            else
              Da.DNum (Da.LitReal (Da.LitExact (Da.ExRat (Rational.num q, Rational.den q))))
        | V.Flo r => Da.DNum (Da.LitReal (Da.LitInexact r))
        | V.Comp (re, im) => Da.DNum (Da.LitComp (rnToLit re, rnToLit im))
        | V.Pair (ca, cd, _) =>
            let
              val id = Option.valOf (findKey (PairPtr ca))
              val cnt = Option.getOpt (IntMap.find (!counts, id), 1)
            in
              if cnt > 1 then
                if IntSet.member (!emitted, id) then Da.DLabelRef id
                else (
                  emitted := IntSet.add (!emitted, id);
                  Da.DLabelDef (id, Da.DPair (emit (!ca), emit (!cd)))
                )
              else
                Da.DPair (emit (!ca), emit (!cd))
            end
        | V.Vec (arr, _) =>
            let
              val id = Option.valOf (findKey (VecPtr arr))
              val cnt = Option.getOpt (IntMap.find (!counts, id), 1)
            in
              if cnt > 1 then
                if IntSet.member (!emitted, id) then Da.DLabelRef id
                else (
                  emitted := IntSet.add (!emitted, id);
                  Da.DLabelDef (id, Da.DVec (Vector.tabulate (Array.length arr, fn i => emit (Array.sub (arr, i)))))
                )
              else
                Da.DVec (Vector.tabulate (Array.length arr, fn i => emit (Array.sub (arr, i))))
            end
        | _ => raise DatumConvError ("non-datum value in eval expression: " ^ V.formatSimple v)
    in
      emit v0
    end

  (* ---- Bidirectional ScmVal.scm_val <-> ScmInterp.value conversion ---- *)

  fun rnToRv (V.RFix n) = I.RInt (IntInf.fromInt n)
    | rnToRv (V.RBig z) = I.RInt z
    | rnToRv (V.RRat q) = I.RRat q
    | rnToRv (V.RFlo f) = I.RFlo f

  fun rvToRn (I.RInt z) =
        if V.fitsFixnum z then V.RFix (IntInf.toInt z) else V.RBig z
    | rvToRn (I.RRat q) = V.RRat q
    | rvToRn (I.RFlo f) = V.RFlo f

  val activeInterpVmRef : I.vm option ref = ref NONE

  fun valToInterp (v0 : V.scm_val) : I.value =
    let
      datatype ptr_key =
          PairK of V.scm_val ref * I.value
        | VecK of V.scm_val array * I.value
        | BoxK of V.scm_val ref * I.value

      val seen : ptr_key list ref = ref []

      fun findPair r =
        case List.find (fn PairK (r0, _) => r = r0 | _ => false) (!seen) of
          SOME (PairK (_, iv)) => SOME iv
        | _ => NONE

      fun findVec a =
        case List.find (fn VecK (a0, _) => a = a0 | _ => false) (!seen) of
          SOME (VecK (_, iv)) => SOME iv
        | _ => NONE

      fun findBox r =
        case List.find (fn BoxK (r0, _) => r = r0 | _ => false) (!seen) of
          SOME (BoxK (_, iv)) => SOME iv
        | _ => NONE

      fun go (v : V.scm_val) : I.value =
        case v of
          V.Nil => I.VNull
        | V.Bool b => I.VBool b
        | V.Void => I.VVoid
        | V.Eof => I.VEof
        | V.Uninit => I.VUninit
        | V.Char c => I.VChar c
        | V.Fix n => I.VInt (IntInf.fromInt n)
        | V.Big z => I.VInt z
        | V.Rat q => I.VRat q
        | V.Flo f => I.VFlo f
        | V.Comp (re, im) => I.VComp (rnToRv re, rnToRv im)
        | V.Sym (_, s) => I.VSym s
        | V.Str (arr, mut) => I.VStr (arr, mut)
        | V.Bytevec (arr, mut) => I.VBytes (arr, mut)
        | V.MultiVal vec => I.VMulti (Vector.map go vec)
        | V.Pair (ca, cd, mut) =>
            (case findPair ca of
               SOME iv => iv
             | NONE =>
                 let
                   val rCa = ref I.VNull
                   val rCd = ref I.VNull
                   val iv = I.VPair (rCa, rCd, mut)
                 in
                   seen := PairK (ca, iv) :: !seen;
                   rCa := go (!ca);
                   rCd := go (!cd);
                   iv
                 end)
        | V.Vec (arr, mut) =>
            (case findVec arr of
               SOME iv => iv
             | NONE =>
                 let
                   val n = Array.length arr
                   val iArr = Array.array (n, I.VNull)
                   val iv = I.VVec (iArr, mut)
                   fun fill i =
                     if i >= n then ()
                     else (Array.update (iArr, i, go (Array.sub (arr, i))); fill (i + 1))
                 in
                   seen := VecK (arr, iv) :: !seen;
                   fill 0;
                   iv
                 end)
        | V.Box r =>
            (case findBox r of
               SOME iv => iv
             | NONE =>
                 let
                   val ir = ref I.VNull
                   val iv = I.VBox ir
                 in
                   seen := BoxK (r, iv) :: !seen;
                   ir := go (!r);
                   iv
                 end)
        | V.Cont (cVal as V.ContVal (_, ws, hs, ps)) =>
            let
              fun kWrapper (I.VOpaque EContProbe) : I.outcome = raise ContCarry cVal
                | kWrapper argVal =
                    (C.invokeCont (cVal, interpToVal argVal);
                     raise BridgeEscaped)
            in
              I.VCont (I.KReified {
                uid = allocBridgeUid (),
                k = kWrapper,
                winders = List.map winderToInterp ws,
                handlers = List.map (fn p => go (V.Proc p)) hs,
                params = List.map (fn (id, cell) => (id, I.VOpaque (OpaqueParamCell cell))) ps
              })
            end
        | _ => I.VOpaque (OpaqueScmVal v)
    in
      go v0
    end

  and interpToVal (v0 : I.value) : V.scm_val =
    let
      datatype ptr_key =
          PairK of I.value ref * V.scm_val
        | VecK of I.value array * V.scm_val
        | BoxK of I.value ref * V.scm_val

      val seen : ptr_key list ref = ref []

      fun findPair r =
        case List.find (fn PairK (r0, _) => r = r0 | _ => false) (!seen) of
          SOME (PairK (_, sv)) => SOME sv
        | _ => NONE

      fun findVec a =
        case List.find (fn VecK (a0, _) => a = a0 | _ => false) (!seen) of
          SOME (VecK (_, sv)) => SOME sv
        | _ => NONE

      fun findBox r =
        case List.find (fn BoxK (r0, _) => r = r0 | _ => false) (!seen) of
          SOME (BoxK (_, sv)) => SOME sv
        | _ => NONE

      fun go (v : I.value) : V.scm_val =
        case v of
          I.VNull => V.Nil
        | I.VBool b => V.Bool b
        | I.VVoid => V.Void
        | I.VEof => V.Eof
        | I.VUninit => V.Uninit
        | I.VChar c => V.Char c
        | I.VInt z => V.intInfToVal z
        | I.VRat q => V.ratToVal q
        | I.VFlo f => V.Flo f
        | I.VComp (re, im) => V.makeComp (rvToRn re, rvToRn im)
        | I.VSym s => V.internSym s
        | I.VStr (arr, mut) => V.Str (arr, mut)
        | I.VBytes (arr, mut) => V.Bytevec (arr, mut)
        | I.VMulti vec => V.MultiVal (Vector.map go vec)
        | I.VPair (ca, cd, mut) =>
            (case findPair ca of
               SOME sv => sv
             | NONE =>
                 let
                   val rCa = ref V.Nil
                   val rCd = ref V.Nil
                   val sv = V.Pair (rCa, rCd, mut)
                 in
                   seen := PairK (ca, sv) :: !seen;
                   rCa := go (!ca);
                   rCd := go (!cd);
                   sv
                 end)
        | I.VVec (arr, mut) =>
            (case findVec arr of
               SOME sv => sv
             | NONE =>
                 let
                   val n = Array.length arr
                   val sArr = Array.array (n, V.Nil)
                   val sv = V.Vec (sArr, mut)
                   fun fill i =
                     if i >= n then ()
                     else (Array.update (sArr, i, go (Array.sub (arr, i))); fill (i + 1))
                 in
                   seen := VecK (arr, sv) :: !seen;
                   fill 0;
                   sv
                 end)
        | I.VBox r =>
            (case findBox r of
               SOME sv => sv
             | NONE =>
                 let
                   val sr = ref V.Nil
                   val sv = V.Box sr
                 in
                   seen := BoxK (r, sv) :: !seen;
                   sr := go (!r);
                   sv
                 end)
        | I.VOpaque (OpaqueScmVal sv) => sv
        | I.VProc _ =>
            V.Proc (V.ProcN (fn (k, argVec) =>
              case !activeInterpVmRef of
                NONE =>
                  C.raiseNonContinuable (R.makeRuntimeError ("apply", "eval VM not initialized", []), k)
              | SOME vm =>
                  let
                    val args = Vector.foldr (fn (a, acc) => valToInterp a :: acc) [] argVec
                    val outOpt =
                      withTopK (k, fn () =>
                        SOME (I.apply (vm, v, args)) handle BridgeEscaped => NONE)
                  in
                    case outOpt of
                      NONE => ()
                    | SOME out => dispatchOutcome (out, k)
                  end))
        | I.VCont (I.KReified {k = targetK, winders, handlers, params, ...}) =>
            ((ignore (targetK (I.VOpaque EContProbe));
              V.Cont (V.ContVal (
                fn argV =>
                  withTopK (peekTopK (), fn () =>
                    let val outOpt = SOME (targetK (valToInterp argV)) handle BridgeEscaped => NONE in
                      case outOpt of
                        NONE => ()
                      | SOME out => dispatchOutcome (out, peekTopK ())
                    end),
                List.map winderToScm winders,
                List.map valToProc handlers,
                List.map paramToScm params)))
             handle ContCarry cVal => V.Cont cVal)
        | I.VOpaque _ => V.Void
    in
      go v0
    end

  and valToProc (v : I.value) : V.proc_val =
    case interpToVal v of
      V.Proc p => p
    | V.Cont (cVal as V.ContVal _) =>
        V.ProcN (fn (_, argVec) =>
          let
            val arg =
              if Vector.length argVec = 1 then Vector.sub (argVec, 0)
              else V.MultiVal argVec
          in
            C.invokeCont (cVal, arg)
          end)
    | other =>
        V.ProcN (fn (k, _) =>
          C.raiseNonContinuable (R.makeAssertionError ("apply", "expected procedure", [other]), k))

  (* Winder ID convention:
       - `ScmControl` generates positive IDs `> 0`.
       - `ScmInterp` generates positive IDs `> 0`, stored in `ScmControl` as `~id` (`< 0`).
       - `ScmControl` positive IDs are presented to `ScmInterp` as `~id` (`< 0`).
     Thus the two ID spaces are strictly disjoint and double-negation is an exact
     round-trip identity. *)
  and winderToInterp (V.Winder (id, b, a)) : I.winder_frame =
    I.Winder {
      id = ~id,
      beforeFn = valToInterp (V.Proc b),
      afterFn = valToInterp (V.Proc a)
    }

  and winderToScm (I.Winder {id, beforeFn, afterFn}) : V.winder =
    V.Winder (~id, valToProc beforeFn, valToProc afterFn)

  and paramToScm (id : int, I.VOpaque (OpaqueParamCell cell)) : int * V.scm_val ref = (id, cell)
    | paramToScm (id, v) = (id, ref (interpToVal v))

  and dispatchOutcome (out : I.outcome, k : V.scm_val -> unit) : unit =
    case out of
      I.Done v => k (interpToVal v)
    | I.Uncaught ex => C.raiseNonContinuable (interpToVal ex, k)
    | I.StepLimit => C.raiseNonContinuable (R.makeRuntimeError ("eval", "step limit exceeded", []), k)

  (* ---- Live ScmInterp.runtime_hooks wired directly to ScmControl ---- *)

  val sharedHooks : I.runtime_hooks =
    let
      fun getWinders () = List.map winderToInterp (!C.winders)
      fun setWinders ws = C.winders := List.map winderToScm ws
      fun getHandlers () = List.map (fn p => valToInterp (V.Proc p)) (!C.handlers)
      fun setHandlers hs = C.handlers := List.map valToProc hs
      fun getParams () = List.map (fn (id, cell) => (id, I.VOpaque (OpaqueParamCell cell))) (!C.params)
      fun setParams ps = C.params := List.map paramToScm ps

      fun reifyCont {k = kInterp, winders, handlers, params} : I.value =
        let
          val capturedTopK = peekTopK ()
          fun kScm (argV : V.scm_val) : unit =
            let
              val outOpt =
                withTopK (capturedTopK, fn () =>
                  SOME (kInterp (valToInterp argV)) handle BridgeEscaped => NONE)
            in
              case outOpt of
                NONE => ()
              | SOME out => dispatchOutcome (out, capturedTopK)
            end
          val cVal =
            V.ContVal (kScm, List.map winderToScm winders,
                       List.map valToProc handlers, List.map paramToScm params)
          fun kWrapper (I.VOpaque EContProbe) : I.outcome = raise ContCarry cVal
            | kWrapper argVal =
                (C.invokeCont (cVal, interpToVal argVal);
                 raise BridgeEscaped)
        in
          I.VCont (I.KReified {
            uid = allocBridgeUid (),
            k = kWrapper,
            winders = winders,
            handlers = handlers,
            params = params
          })
        end

      fun invokeCont (I.VCont (I.KReified {k = targetK, ...}), argVal : I.value) : I.outcome option =
            SOME (targetK argVal)
        | invokeCont _ = NONE

      fun liftCont (kInterp : I.value -> I.outcome) : I.value =
        reifyCont {
          k = kInterp,
          winders = getWinders (),
          handlers = getHandlers (),
          params = getParams ()
        }
    in
      {
        getWinders = getWinders,
        setWinders = setWinders,
        getHandlers = getHandlers,
        setHandlers = setHandlers,
        getParams = getParams,
        setParams = setParams,
        reifyCont = reifyCont,
        invokeCont = invokeCont,
        liftCont = liftCont
      }
    end

  (* ---- Bridge applyOpaque & extraPrims for ScmInterp ---- *)

  fun bridgeApplyOpaque (fnVal : I.value, args : I.value list, kInterp : I.value -> I.outcome, _ : Cr.span)
      : I.outcome option =
    case fnVal of
      I.VOpaque (OpaqueScmVal (V.Proc p)) =>
        let
          val capturedTopK = peekTopK ()
          val resultOutcome : I.outcome option ref = ref NONE
          val isDirectCall = ref true
          val scmArgs = Vector.fromList (List.map interpToVal args)
          fun kAfter (resVal : V.scm_val) : unit =
            let
              val out = kInterp (valToInterp resVal)
            in
              if !isDirectCall then
                resultOutcome := SOME out
              else
                dispatchOutcome (out, capturedTopK)
            end
          val () = C.callProcN (p, kAfter, scmArgs)
          val () = isDirectCall := false
        in
          case !resultOutcome of
            SOME out => SOME out
          | NONE => raise BridgeEscaped
        end
    | I.VOpaque (OpaqueScmVal (V.Cont cVal)) =>
        let
          val argVal =
            case args of
              [x] => interpToVal x
            | _ => V.MultiVal (Vector.fromList (List.map interpToVal args))
        in
          C.invokeCont (cVal, argVal);
          raise BridgeEscaped
        end
    | I.VOpaque (OpaqueScmVal (p as V.Param _)) =>
        (case args of
           [] =>
             let
               val () = C.clearError ()
               val v = C.paramRef p
             in
               case C.takeError () of
                 SOME exn => SOME (I.Uncaught (valToInterp exn))
               | NONE => SOME (kInterp (valToInterp v))
             end
         | [newV] =>
             let
               val capturedTopK = peekTopK ()
               val resultOutcome : I.outcome option ref = ref NONE
               val isDirectCall = ref true
               fun kAfter (resVal : V.scm_val) : unit =
                 let val out = kInterp (valToInterp resVal) in
                   if !isDirectCall then resultOutcome := SOME out
                   else dispatchOutcome (out, capturedTopK)
                 end
               val () = C.paramSetCps (p, interpToVal newV, kAfter)
               val () = isDirectCall := false
             in
               case !resultOutcome of
                 SOME out => SOME out
               | NONE => raise BridgeEscaped
             end
         | _ => NONE)
    | _ => NONE

  fun callPrimViaRuntime (nm : string, args : I.value list) : I.prim_result =
    let
      val () = C.clearError ()
      val v = Pr.callPrimDirect (nm, List.map interpToVal args)
    in
      case C.takeError () of
        SOME exn => I.PrimRaise (valToInterp exn)
      | NONE => I.PrimVal (valToInterp v)
    end

  fun bridgeExtraPrims () : (string * (I.value list -> I.prim_result)) list =
    let
      fun wrap name = (name, fn args => callPrimViaRuntime (name, args))
      val delegated = [
        "display", "write", "write-shared", "write-simple", "newline",
        "write-char", "read-char", "peek-char", "flush-output-port",
        "get-char", "lookahead-char", "put-char", "get-u8", "lookahead-u8", "put-u8",
        "port?", "input-port?", "output-port?", "binary-port?", "textual-port?",
        "current-input-port", "current-output-port", "current-error-port",
        "close-port", "open-input-string", "open-output-string",
        "open-input-bytevector", "open-output-bytevector",
        "string->utf8", "utf8->string", "bytevector-copy", "bytevector=?",
        "native-endianness", "bytevector-s8-ref", "bytevector-s8-set!",
        "record?", "condition?", "condition", "simple-conditions",
        "error-object?", "error-object-message", "error-object-irritants",
        "read-error?", "file-error?",
        "file-exists?", "delete-file", "command-line",
        "current-second", "current-jiffy", "jiffies-per-second",
        "expt", "div", "mod", "div-and-mod", "div0", "mod0", "div0-and-mod0",
        "floor/", "floor-quotient", "floor-remainder",
        "truncate/", "truncate-quotient", "truncate-remainder",
        "exact-integer-sqrt", "numerator", "denominator",
        "floor", "ceiling", "truncate", "round", "rationalize",
        "exact", "inexact->exact", "inexact", "exact->inexact",
        "make-rectangular", "make-polar", "real-part", "imag-part", "magnitude", "angle",
        "exp", "log", "sqrt", "sin", "cos", "tan", "asin", "acos", "atan",
        "real-valued?", "rational-valued?", "integer-valued?", "exact-integer?",
        "finite?", "infinite?", "nan?",
        "char-upcase", "char-downcase", "char-titlecase", "char-foldcase",
        "char-alphabetic?", "char-numeric?", "char-whitespace?",
        "char-upper-case?", "char-lower-case?", "char-title-case?", "digit-value",
        "string-ci=?", "string-upcase", "string-downcase", "string-titlecase",
        "string-foldcase", "string-normalize-nfd", "string-normalize-nfkd",
        "string-normalize-nfc", "string-normalize-nfkc",
        "symbol-hash", "string-hash", "string-ci-hash", "equal-hash",
        "make-eq-hashtable", "make-eqv-hashtable", "make-hashtable",
        "hashtable?", "hashtable-size", "hashtable-mutable?", "hashtable-copy",
        "hashtable-clear!", "hashtable-keys", "hashtable-entries",
        "fixnum-width", "least-fixnum", "greatest-fixnum",
        "fxdiv", "fxmod", "fxdiv0", "fxmod0",
        "fxnot", "fxand", "fxior", "fxxor", "fxif",
        "fxbit-count", "fxlength", "fxfirst-bit-set", "fxbit-set?",
        "fxcopy-bit", "fxbit-field", "fxcopy-bit-field",
        "fxarithmetic-shift", "fxarithmetic-shift-left", "fxarithmetic-shift-right",
        "fxrotate-bit-field", "fxreverse-bit-field",
        "bitwise-not", "bitwise-and", "bitwise-ior", "bitwise-xor", "bitwise-if",
        "bitwise-bit-count", "bitwise-length", "bitwise-first-bit-set",
        "bitwise-bit-set?", "bitwise-copy-bit", "bitwise-bit-field",
        "bitwise-copy-bit-field", "bitwise-arithmetic-shift",
        "bitwise-arithmetic-shift-left", "bitwise-arithmetic-shift-right",
        "bitwise-rotate-bit-field", "bitwise-reverse-bit-field",
        "promise?", "parameter?", "box", "box?", "unbox", "set-box!"
      ]
      fun procPred [I.VProc _] = I.PrimVal (I.VBool true)
        | procPred [I.VCont _] = I.PrimVal (I.VBool true)
        | procPred [I.VOpaque (OpaqueScmVal (V.Proc _))] = I.PrimVal (I.VBool true)
        | procPred [I.VOpaque (OpaqueScmVal (V.Cont _))] = I.PrimVal (I.VBool true)
        | procPred [I.VOpaque (OpaqueScmVal (V.Param _))] = I.PrimVal (I.VBool true)
        | procPred [_] = I.PrimVal (I.VBool false)
        | procPred args = I.PrimRaise (valToInterp (R.makeAssertionError ("procedure?", "expected 1 argument", List.map interpToVal args)))
      fun eqPrim [I.VOpaque (OpaqueScmVal a), I.VOpaque (OpaqueScmVal b)] =
            I.PrimVal (I.VBool (V.eq (a, b)))
        | eqPrim [a, b] =
            let
              val eq =
                case (a, b) of
                  (I.VNull, I.VNull) => true
                | (I.VBool x, I.VBool y) => x = y
                | (I.VVoid, I.VVoid) => true
                | (I.VEof, I.VEof) => true
                | (I.VChar x, I.VChar y) => x = y
                | (I.VSym x, I.VSym y) => x = y
                | (I.VInt x, I.VInt y) => x = y
                | (I.VPair (r1, _, _), I.VPair (r2, _, _)) => r1 = r2
                | (I.VStr (a1, _), I.VStr (a2, _)) => a1 = a2
                | (I.VVec (a1, _), I.VVec (a2, _)) => a1 = a2
                | (I.VBytes (a1, _), I.VBytes (a2, _)) => a1 = a2
                | (I.VBox r1, I.VBox r2) => r1 = r2
                | (I.VProc (I.PClosure c1), I.VProc (I.PClosure c2)) => #uid c1 = #uid c2
                | (I.VProc (I.PPrim (u1, _)), I.VProc (I.PPrim (u2, _))) => u1 = u2
                | (I.VCont (I.KReified k1), I.VCont (I.KReified k2)) => #uid k1 = #uid k2
                | (I.VUninit, I.VUninit) => true
                | _ => false
            in
              I.PrimVal (I.VBool eq)
            end
        | eqPrim args = I.PrimRaise (valToInterp (R.makeAssertionError ("eq?", "expected 2 arguments", List.map interpToVal args)))
    in
      ("procedure?", procPred) :: ("eq?", eqPrim) :: List.map wrap delegated
    end

  (* ---- Boot helpers installed inside eval environments ---- *)

  local
    val sp = Cr.noSpan
    val nextS = ref 800000
    val nextL = ref 800000
    fun fs () = let val s = !nextS in nextS := s + 1; s end
    fun fl () = let val l = !nextL in nextL := l + 1; l end
    fun lam (nm, ps, body) =
      Cr.Lam {id = fl (), name = SOME nm, clauses = [(Cr.Fixed (List.length ps), ps, body)], span = sp}
    fun prim (nm, args) = Cr.PrimOp (nm, args, sp)
    fun app (f, args) = Cr.App (f, args, sp)

    fun mkCxr (nm : string, ops : bool list) () : Cr.core_exp =
      let
        val p = fs ()
        val body = List.foldr (fn (isCar, acc) => prim (if isCar then "car" else "cdr", [acc])) (Cr.Var p) ops
      in
        lam (nm, [p], body)
      end

    fun mkListRef () : Cr.core_exp =
      let val xs = fs () val k = fs () val go = fs () val l = fs () val i = fs () in
        lam ("list-ref", [xs, k],
          Cr.LetrecStar ([(go, lam ("list-ref-go", [l, i],
            Cr.If (prim ("=", [Cr.Var i, Cr.Lit (Cr.CInt 0)]),
              prim ("car", [Cr.Var l]),
              app (Cr.Var go, [prim ("cdr", [Cr.Var l]), prim ("-", [Cr.Var i, Cr.Lit (Cr.CInt 1)])]))))],
            app (Cr.Var go, [Cr.Var xs, Cr.Var k])))
      end

    fun mkListTail () : Cr.core_exp =
      let val xs = fs () val k = fs () val go = fs () val l = fs () val i = fs () in
        lam ("list-tail", [xs, k],
          Cr.LetrecStar ([(go, lam ("list-tail-go", [l, i],
            Cr.If (prim ("=", [Cr.Var i, Cr.Lit (Cr.CInt 0)]),
              Cr.Var l,
              app (Cr.Var go, [prim ("cdr", [Cr.Var l]), prim ("-", [Cr.Var i, Cr.Lit (Cr.CInt 1)])]))))],
            app (Cr.Var go, [Cr.Var xs, Cr.Var k])))
      end

    fun mkMem (nm : string, predPrim : string, allowPredArg : bool) () : Cr.core_exp =
      let
        val x = fs () val lst = fs () val go = fs () val l = fs ()
        val cl2 =
          (Cr.Fixed 2, [x, lst],
            Cr.LetrecStar ([(go, lam (nm ^ "-go", [l],
              Cr.If (prim ("null?", [Cr.Var l]),
                Cr.Lit (Cr.CBool false),
                Cr.If (prim (predPrim, [Cr.Var x, prim ("car", [Cr.Var l])]),
                  Cr.Var l,
                  app (Cr.Var go, [prim ("cdr", [Cr.Var l])])))))],
              app (Cr.Var go, [Cr.Var lst])))
        val clauses =
          if allowPredArg then
            let val x3 = fs () val lst3 = fs () val eqFn = fs () val go3 = fs () val l3 = fs () in
              [cl2,
               (Cr.Fixed 3, [x3, lst3, eqFn],
                 Cr.LetrecStar ([(go3, lam (nm ^ "-pred-go", [l3],
                   Cr.If (prim ("null?", [Cr.Var l3]),
                     Cr.Lit (Cr.CBool false),
                     Cr.If (app (Cr.Var eqFn, [Cr.Var x3, prim ("car", [Cr.Var l3])]),
                       Cr.Var l3,
                       app (Cr.Var go3, [prim ("cdr", [Cr.Var l3])])))))],
                   app (Cr.Var go3, [Cr.Var lst3])))]
            end
          else [cl2]
      in
        Cr.Lam {id = fl (), name = SOME nm, clauses = clauses, span = sp}
      end

    fun mkAssoc (nm : string, predPrim : string, allowPredArg : bool) () : Cr.core_exp =
      let
        val k = fs () val lst = fs () val go = fs () val l = fs () val entry = fs ()
        val cl2 =
          (Cr.Fixed 2, [k, lst],
            Cr.LetrecStar ([(go, lam (nm ^ "-go", [l],
              Cr.If (prim ("null?", [Cr.Var l]),
                Cr.Lit (Cr.CBool false),
                Cr.Let ([(entry, prim ("car", [Cr.Var l]))],
                  Cr.If (prim (predPrim, [Cr.Var k, prim ("car", [Cr.Var entry])]),
                    Cr.Var entry,
                    app (Cr.Var go, [prim ("cdr", [Cr.Var l])]))))))],
              app (Cr.Var go, [Cr.Var lst])))
        val clauses =
          if allowPredArg then
            let val k3 = fs () val lst3 = fs () val eqFn = fs () val go3 = fs () val l3 = fs () val entry3 = fs () in
              [cl2,
               (Cr.Fixed 3, [k3, lst3, eqFn],
                 Cr.LetrecStar ([(go3, lam (nm ^ "-pred-go", [l3],
                   Cr.If (prim ("null?", [Cr.Var l3]),
                     Cr.Lit (Cr.CBool false),
                     Cr.Let ([(entry3, prim ("car", [Cr.Var l3]))],
                       Cr.If (app (Cr.Var eqFn, [Cr.Var k3, prim ("car", [Cr.Var entry3])]),
                         Cr.Var entry3,
                         app (Cr.Var go3, [prim ("cdr", [Cr.Var l3])]))))))],
                   app (Cr.Var go3, [Cr.Var lst3])))]
            end
          else [cl2]
      in
        Cr.Lam {id = fl (), name = SOME nm, clauses = clauses, span = sp}
      end

    fun mkMap () : Cr.core_exp =
      let
        val f = fs () val xs = fs () val go = fs () val l = fs ()
        val fn2 = fs () val l1 = fs () val rest = fs ()
        val goN = fs () val ls = fs () val cars = fs () val c1 = fs ()
        val cdrs = fs () val c2 = fs () val anyNull = fs () val c3 = fs ()
      in
        Cr.Lam {
          id = fl (), name = SOME "map", span = sp,
          clauses = [
            (Cr.Fixed 2, [f, xs],
              Cr.LetrecStar ([(go, lam ("map-go", [l],
                Cr.If (prim ("null?", [Cr.Var l]), Cr.Lit Cr.CNull,
                  prim ("cons", [app (Cr.Var f, [prim ("car", [Cr.Var l])]),
                                 app (Cr.Var go, [prim ("cdr", [Cr.Var l])])]))))],
                app (Cr.Var go, [Cr.Var xs]))),
            (Cr.AtLeast 2, [fn2, l1, rest],
              Cr.LetrecStar ([
                (anyNull, lam ("any-null?", [c3],
                  Cr.If (prim ("null?", [Cr.Var c3]), Cr.Lit (Cr.CBool false),
                    Cr.If (prim ("null?", [prim ("car", [Cr.Var c3])]), Cr.Lit (Cr.CBool true),
                      app (Cr.Var anyNull, [prim ("cdr", [Cr.Var c3])]))))),
                (cars, lam ("map-cars", [c1],
                  Cr.If (prim ("null?", [Cr.Var c1]), Cr.Lit Cr.CNull,
                    prim ("cons", [prim ("car", [prim ("car", [Cr.Var c1])]),
                                   app (Cr.Var cars, [prim ("cdr", [Cr.Var c1])])])))),
                (cdrs, lam ("map-cdrs", [c2],
                  Cr.If (prim ("null?", [Cr.Var c2]), Cr.Lit Cr.CNull,
                    prim ("cons", [prim ("cdr", [prim ("car", [Cr.Var c2])]),
                                   app (Cr.Var cdrs, [prim ("cdr", [Cr.Var c2])])])))),
                (goN, lam ("map-n", [ls],
                  Cr.If (app (Cr.Var anyNull, [Cr.Var ls]), Cr.Lit Cr.CNull,
                    prim ("cons", [
                      prim ("$apply", [Cr.Var fn2, app (Cr.Var cars, [Cr.Var ls])]),
                      app (Cr.Var goN, [app (Cr.Var cdrs, [Cr.Var ls])])
                    ]))))
              ],
                app (Cr.Var goN, [prim ("cons", [Cr.Var l1, Cr.Var rest])])))
          ]
        }
      end

    fun mkForEach () : Cr.core_exp =
      let
        val f = fs () val xs = fs () val go = fs () val l = fs ()
        val fn2 = fs () val l1 = fs () val rest = fs ()
        val goN = fs () val ls = fs () val cars = fs () val c1 = fs ()
        val cdrs = fs () val c2 = fs () val anyNull = fs () val c3 = fs ()
      in
        Cr.Lam {
          id = fl (), name = SOME "for-each", span = sp,
          clauses = [
            (Cr.Fixed 2, [f, xs],
              Cr.LetrecStar ([(go, lam ("for-each-go", [l],
                Cr.If (prim ("null?", [Cr.Var l]), Cr.Lit Cr.CVoid,
                  Cr.Begin [
                    app (Cr.Var f, [prim ("car", [Cr.Var l])]),
                    app (Cr.Var go, [prim ("cdr", [Cr.Var l])])
                  ])))],
                app (Cr.Var go, [Cr.Var xs]))),
            (Cr.AtLeast 2, [fn2, l1, rest],
              Cr.LetrecStar ([
                (anyNull, lam ("any-null?", [c3],
                  Cr.If (prim ("null?", [Cr.Var c3]), Cr.Lit (Cr.CBool false),
                    Cr.If (prim ("null?", [prim ("car", [Cr.Var c3])]), Cr.Lit (Cr.CBool true),
                      app (Cr.Var anyNull, [prim ("cdr", [Cr.Var c3])]))))),
                (cars, lam ("fe-cars", [c1],
                  Cr.If (prim ("null?", [Cr.Var c1]), Cr.Lit Cr.CNull,
                    prim ("cons", [prim ("car", [prim ("car", [Cr.Var c1])]),
                                   app (Cr.Var cars, [prim ("cdr", [Cr.Var c1])])])))),
                (cdrs, lam ("fe-cdrs", [c2],
                  Cr.If (prim ("null?", [Cr.Var c2]), Cr.Lit Cr.CNull,
                    prim ("cons", [prim ("cdr", [prim ("car", [Cr.Var c2])]),
                                   app (Cr.Var cdrs, [prim ("cdr", [Cr.Var c2])])])))),
                (goN, lam ("fe-n", [ls],
                  Cr.If (app (Cr.Var anyNull, [Cr.Var ls]), Cr.Lit Cr.CVoid,
                    Cr.Begin [
                      prim ("$apply", [Cr.Var fn2, app (Cr.Var cars, [Cr.Var ls])]),
                      app (Cr.Var goN, [app (Cr.Var cdrs, [Cr.Var ls])])
                    ])))
              ],
                app (Cr.Var goN, [prim ("cons", [Cr.Var l1, Cr.Var rest])])))
          ]
        }
      end

    fun mkVecToList () : Cr.core_exp =
      let val v = fs () val go = fs () val i = fs () val acc = fs () in
        lam ("vector->list", [v],
          Cr.LetrecStar ([(go, lam ("v2l-go", [i, acc],
            Cr.If (prim ("<", [Cr.Var i, Cr.Lit (Cr.CInt 0)]), Cr.Var acc,
              app (Cr.Var go, [prim ("-", [Cr.Var i, Cr.Lit (Cr.CInt 1)]),
                               prim ("cons", [prim ("vector-ref", [Cr.Var v, Cr.Var i]), Cr.Var acc])]))))],
            app (Cr.Var go, [prim ("-", [prim ("vector-length", [Cr.Var v]), Cr.Lit (Cr.CInt 1)]), Cr.Lit Cr.CNull])))
      end

    fun mkListToVec () : Cr.core_exp =
      let val xs = fs () val len = fs () val vec = fs () val go = fs () val i = fs () val l = fs () in
        lam ("list->vector", [xs],
          Cr.Let ([(len, prim ("length", [Cr.Var xs]))],
            Cr.Let ([(vec, prim ("make-vector", [Cr.Var len]))],
              Cr.LetrecStar ([(go, lam ("l2v-go", [i, l],
                Cr.If (prim ("null?", [Cr.Var l]), Cr.Var vec,
                  Cr.Begin [
                    prim ("vector-set!", [Cr.Var vec, Cr.Var i, prim ("car", [Cr.Var l])]),
                    app (Cr.Var go, [prim ("+", [Cr.Var i, Cr.Lit (Cr.CInt 1)]), prim ("cdr", [Cr.Var l])])
                  ])))],
                app (Cr.Var go, [Cr.Lit (Cr.CInt 0), Cr.Var xs])))))
      end

    fun mkStrToList () : Cr.core_exp =
      let val s = fs () val go = fs () val i = fs () val acc = fs () in
        lam ("string->list", [s],
          Cr.LetrecStar ([(go, lam ("s2l-go", [i, acc],
            Cr.If (prim ("<", [Cr.Var i, Cr.Lit (Cr.CInt 0)]), Cr.Var acc,
              app (Cr.Var go, [prim ("-", [Cr.Var i, Cr.Lit (Cr.CInt 1)]),
                               prim ("cons", [prim ("string-ref", [Cr.Var s, Cr.Var i]), Cr.Var acc])]))))],
            app (Cr.Var go, [prim ("-", [prim ("string-length", [Cr.Var s]), Cr.Lit (Cr.CInt 1)]), Cr.Lit Cr.CNull])))
      end

    fun mkListToStr () : Cr.core_exp =
      let val xs = fs () val len = fs () val s = fs () val go = fs () val i = fs () val l = fs () in
        lam ("list->string", [xs],
          Cr.Let ([(len, prim ("length", [Cr.Var xs]))],
            Cr.Let ([(s, prim ("make-string", [Cr.Var len]))],
              Cr.LetrecStar ([(go, lam ("l2s-go", [i, l],
                Cr.If (prim ("null?", [Cr.Var l]), Cr.Var s,
                  Cr.Begin [
                    prim ("string-set!", [Cr.Var s, Cr.Var i, prim ("car", [Cr.Var l])]),
                    app (Cr.Var go, [prim ("+", [Cr.Var i, Cr.Lit (Cr.CInt 1)]), prim ("cdr", [Cr.Var l])])
                  ])))],
                app (Cr.Var go, [Cr.Lit (Cr.CInt 0), Cr.Var xs])))))
      end

    fun mkPrimWrap (nm : string, ar : Cr.prim_arity) : Cr.core_exp =
      let
        fun cl n =
          let val ps = List.tabulate (n, fn _ => fs ()) in
            (Cr.Fixed n, ps, prim (nm, List.map Cr.Var ps))
          end
        val clauses =
          case ar of
            Cr.PrimExact n => [cl n]
          | Cr.PrimRange (lo, hi) => List.tabulate (hi - lo + 1, fn i => cl (lo + i))
          | Cr.PrimAtLeast n => List.tabulate (Int.max (1, 5 - n), fn i => cl (n + i))
      in
        Cr.Lam {id = fl (), name = SOME nm, clauses = clauses, span = sp}
      end
  in
    val bootHelpers : (string * (unit -> Cr.core_exp)) list = [
      ("caar", mkCxr ("caar", [true, true])),
      ("cadr", mkCxr ("cadr", [true, false])),
      ("cdar", mkCxr ("cdar", [false, true])),
      ("cddr", mkCxr ("cddr", [false, false])),
      ("caaar", mkCxr ("caaar", [true, true, true])),
      ("caadr", mkCxr ("caadr", [true, true, false])),
      ("cadar", mkCxr ("cadar", [true, false, true])),
      ("caddr", mkCxr ("caddr", [true, false, false])),
      ("cdaar", mkCxr ("cdaar", [false, true, true])),
      ("cdadr", mkCxr ("cdadr", [false, true, false])),
      ("cddar", mkCxr ("cddar", [false, false, true])),
      ("cdddr", mkCxr ("cdddr", [false, false, false])),
      ("list-ref", mkListRef),
      ("list-tail", mkListTail),
      ("memq", mkMem ("memq", "eq?", false)),
      ("memv", mkMem ("memv", "eqv?", false)),
      ("assq", mkAssoc ("assq", "eq?", false)),
      ("assv", mkAssoc ("assv", "eqv?", false)),
      ("map", mkMap),
      ("for-each", mkForEach),
      ("vector->list", mkVecToList),
      ("list->vector", mkListToVec),
      ("string->list", mkStrToList),
      ("list->string", mkListToStr)
    ]
    val mkMemFn = mkMem
    val mkAssocFn = mkAssoc
    val mkPrimWrapFn = mkPrimWrap
  end

  val sharedInteractionRef : eval_env option ref = ref NONE
  val reportEnvMakerRef : (bool * string * V.scm_val -> V.scm_val) ref = ref (fn _ => V.Void)

  fun bridge_eval_proc () : V.scm_val =
    V.Proc (V.ProcN (fn (k, args) =>
      let val n = Vector.length args in
        if n = 2 then
          let
            val kVal = C.reifyCont k
            val vec = Vector.fromList [kVal, Vector.sub (args, 0), Vector.sub (args, 1)]
          in
            ScmSupport.rt_eval_cps vec
          end
        else
          C.raiseNonContinuable (
            R.makeAssertionError ("eval", "expected 2 arguments", Vector.foldr op:: [] args), k)
      end))

  fun bridge_load_proc () : V.scm_val =
    V.Proc (V.ProcN (fn (k, args) =>
      let val n = Vector.length args in
        if n = 1 then
          let
            val kVal = C.reifyCont k
            val vec = Vector.fromList [kVal, Vector.sub (args, 0)]
          in
            ScmSupport.rt_load_cps vec
          end
        else if n = 2 then
          let
            val kVal = C.reifyCont k
            val vec = Vector.fromList [kVal, Vector.sub (args, 0), Vector.sub (args, 1)]
          in
            ScmSupport.rt_load_cps vec
          end
        else
          C.raiseNonContinuable (
            R.makeAssertionError ("load", "expected 1 or 2 arguments", Vector.foldr op:: [] args), k)
      end))

  fun bridge_environment_proc () : V.scm_val =
    V.Proc (V.ProcN (fn (k, args) =>
      let
        val () = C.clearError ()
        val res = ScmSupport.rt_environment args
      in
        case C.takeError () of
          SOME exn => C.raiseNonContinuable (exn, k)
        | NONE => k res
      end))

  fun bridge_interaction_environment_proc () : V.scm_val =
    V.Proc (V.Proc0 (fn k =>
      let
        val () = C.clearError ()
        val res = ScmSupport.rt_interaction_environment ()
      in
        case C.takeError () of
          SOME exn => C.raiseNonContinuable (exn, k)
        | NONE => k res
      end))

  fun bridge_scheme_report_environment_proc () : V.scm_val =
    V.Proc (V.Proc1 (fn (k, verVal) =>
      let
        val () = C.clearError ()
        val res = !reportEnvMakerRef (false, "scheme-report-environment", verVal)
      in
        case C.takeError () of
          SOME exn => C.raiseNonContinuable (exn, k)
        | NONE => k res
      end))

  fun bridge_null_environment_proc () : V.scm_val =
    V.Proc (V.Proc1 (fn (k, verVal) =>
      let
        val () = C.clearError ()
        val res = !reportEnvMakerRef (true, "null-environment", verVal)
      in
        case C.takeError () of
          SOME exn => C.raiseNonContinuable (exn, k)
        | NONE => k res
      end))

  fun buildEvalBootEnv (cfg : D.config, mutable : bool, nullOnly : bool) : eval_env =
    let
      val emptyProg : Cr.program = {globals = [], init = Cr.Lit Cr.CVoid}
      val vmCfg : I.config = {
        steps = NONE,
        debug = I.defaultDebugHooks,
        extraPrims = bridgeExtraPrims (),
        applyOpaque = SOME bridgeApplyOpaque
      }
      val vm = I.createWithHooks (emptyProg, vmCfg, sharedHooks)
      val () = if mutable then activeInterpVmRef := SOME vm else ()

      val expEnv0 =
        if nullOnly then
          let
            val full0 = Ex.initialEnv cfg
            val syntaxNames = [
              "quote", "lambda", "if", "set!", "begin",
              "cond", "case", "and", "or", "let", "let*", "letrec",
              "do", "quasiquote", "unquote", "unquote-splicing",
              "define", "else", "=>",
              "define-syntax", "let-syntax", "letrec-syntax",
              "syntax-rules", "..."
            ]
            val bs = Ex.exportBindings (full0, syntaxNames)
          in
            Ex.importBindings (Ex.emptyEnv cfg, bs, 0)
          end
        else
          Ex.initialEnv cfg

      val expEnvRef = ref expEnv0
      val nextSId = ref 1

      fun bindHelper (nm : string, fnExp : Cr.core_exp) : unit =
        let
          val slot = !nextSId
          val () = nextSId := slot + 1
          val () = expEnvRef := Ex.bindGlobal (!expEnvRef, nm, 0, Sc.empty, evalBootLib, slot)
        in
          case I.evalExp (vm, fnExp) of
            I.Done v => I.setGlobal (vm, evalBootLib, slot, v)
          | _ => ()
        end

      fun bindVal (nm : string, v : V.scm_val) : unit =
        let
          val slot = !nextSId
          val () = nextSId := slot + 1
          val () = expEnvRef := Ex.bindGlobal (!expEnvRef, nm, 0, Sc.empty, evalBootLib, slot)
        in
          I.setGlobal (vm, evalBootLib, slot, valToInterp v)
        end

      val () =
        if nullOnly then ()
        else (
          List.app (fn (nm, mk) => bindHelper (nm, mk ())) bootHelpers;
          bindHelper ("member", mkMemFn ("member", "equal?", #std cfg = D.R7rsSmall) ());
          bindHelper ("assoc", mkAssocFn ("assoc", "equal?", #std cfg = D.R7rsSmall) ());
          List.app (fn (nm, ar) => bindHelper (nm, mkPrimWrapFn (nm, ar))) [
            ("display", Cr.PrimRange (1, 2)),
            ("write", Cr.PrimRange (1, 2)),
            ("newline", Cr.PrimRange (0, 1)),
            ("write-char", Cr.PrimRange (1, 2)),
            ("read-char", Cr.PrimRange (0, 1)),
            ("peek-char", Cr.PrimRange (0, 1)),
            ("flush-output-port", Cr.PrimRange (0, 1)),
            ("command-line", Cr.PrimExact 0),
            ("string->utf8", Cr.PrimExact 1),
            ("utf8->string", Cr.PrimExact 1),
            ("bytevector-copy", Cr.PrimRange (1, 3)),
            ("bytevector=?", Cr.PrimExact 2),
            ("open-input-string", Cr.PrimExact 1),
            ("open-output-string", Cr.PrimExact 0),
            ("close-port", Cr.PrimExact 1),
            ("port?", Cr.PrimExact 1),
            ("input-port?", Cr.PrimExact 1),
            ("output-port?", Cr.PrimExact 1),
            ("expt", Cr.PrimExact 2),
            ("sqrt", Cr.PrimExact 1),
            ("floor", Cr.PrimExact 1),
            ("ceiling", Cr.PrimExact 1),
            ("truncate", Cr.PrimExact 1),
            ("round", Cr.PrimExact 1)
          ];
          bindVal ("eval", bridge_eval_proc ());
          bindVal ("load", bridge_load_proc ());
          bindVal ("environment", bridge_environment_proc ());
          bindVal ("interaction-environment", bridge_interaction_environment_proc ());
          bindVal ("scheme-report-environment", bridge_scheme_report_environment_proc ());
          bindVal ("null-environment", bridge_null_environment_proc ())
        )
    in
      EvalEnv {
        cfg = cfg,
        expandEnv = expEnvRef,
        vm = vm,
        topSlots = ref StringMap.empty,
        nextSlot = ref 1,
        mutable = mutable
      }
    end

  (* ---- Shared interaction environment (created lazily) ---- *)

  fun getInteractionEnv () : eval_env =
    case !sharedInteractionRef of
      SOME ee => ee
    | NONE =>
        let val ee = buildEvalBootEnv (D.defaultConfig, true, false) in
          sharedInteractionRef := SOME ee;
          ee
        end

  (* ---- Hygienic top-level evaluation pipeline (handles define / begin / macros) ---- *)

  and evalStxsCps (EvalEnv ee : eval_env, stxs : Stx.stx list, k : V.scm_val -> unit) : unit =
    let
      val vm = #vm ee
      val _ = activeInterpVmRef := SOME vm

      datatype eval_step =
          StepDef of int * Stx.stx
        | StepForm of Stx.stx

      fun allocTopSlot (nm : string, scs : Sc.t) : int =
        let
          val key = nm ^ "\000" ^ Sc.encode scs
        in
          case StringMap.find (!(#topSlots ee), key) of
            SOME s => s
          | NONE =>
              let val s = !(#nextSlot ee) in
                #nextSlot ee := s + 1;
                #topSlots ee := StringMap.insert (!(#topSlots ee), key, s);
                s
              end
        end

      fun parseTopDefine (args : Stx.stx list, dSp : S.span) : Stx.stx * Stx.stx =
        case args of
          [id, rhs] =>
            if Stx.isIdentifier id then (id, rhs)
            else
              (case Stx.syntaxPair id of
                 SOME (fnId, formals) =>
                   if Stx.isIdentifier fnId then
                     (fnId, Stx.makeList ([Stx.makeIdent ("lambda", Sc.empty, dSp), formals, rhs], dSp))
                   else raise Ex.ExpandError (Stx.syntaxSourceSpan fnId, "define: expected identifier")
               | NONE => raise Ex.ExpandError (Stx.syntaxSourceSpan id, "define: expected identifier"))
        | (sigS :: rhs1 :: rest) =>
            (case Stx.syntaxPair sigS of
               SOME (fnId, formals) =>
                 if Stx.isIdentifier fnId then
                   (fnId, Stx.makeList (Stx.makeIdent ("lambda", Sc.empty, dSp) :: formals :: rhs1 :: rest, dSp))
                 else raise Ex.ExpandError (Stx.syntaxSourceSpan fnId, "define: expected identifier")
             | NONE => raise Ex.ExpandError (dSp, "define: expected 2 arguments"))
        | _ => raise Ex.ExpandError (dSp, "define: malformed syntax")

      fun expandOutermost (cur : Stx.stx) : Stx.stx =
        let
          val (next, did) = Ex.expand1 (!(#expandEnv ee), cur)
        in
          if did then expandOutermost next else cur
        end

      fun isCoreKw (opS : Stx.stx, kw : string) : bool =
        Ex.freeIdentifierEq (!(#expandEnv ee), 0, opS, Stx.makeIdent (kw, Sc.empty, S.noSpan))

      fun collectSteps (forms : Stx.stx list, acc : eval_step list) : eval_step list =
        case forms of
          [] => List.rev acc
        | f :: rest =>
            let
              val f' = expandOutermost f
              val fsp = Stx.syntaxSourceSpan f'
            in
              case Stx.syntaxPair f' of
                SOME (opS, argsS) =>
                  if Stx.isIdentifier opS andalso isCoreKw (opS, "begin") then
                    (case Stx.syntaxList argsS of
                       SOME subs => collectSteps (subs @ rest, acc)
                     | NONE => raise Ex.ExpandError (fsp, "begin: malformed syntax"))
                  else if Stx.isIdentifier opS andalso isCoreKw (opS, "define") then
                    (case Stx.syntaxList argsS of
                       SOME args =>
                         let
                           val (lhs, rhs) = parseTopDefine (args, fsp)
                           val nm = Option.valOf (Stx.identName lhs)
                           val scs = Option.valOf (Stx.identScopes lhs)
                           val slot = allocTopSlot (nm, scs)
                           val () =
                             #expandEnv ee :=
                               Ex.bindGlobal (!(#expandEnv ee), nm, 0, scs, evalDynLib, slot)
                         in
                           collectSteps (rest, StepDef (slot, rhs) :: acc)
                         end
                     | NONE => raise Ex.ExpandError (fsp, "define: malformed syntax"))
                  else
                    collectSteps (rest, StepForm f' :: acc)
              | NONE => collectSteps (rest, StepForm f' :: acc)
            end

      fun compileStep (step : eval_step) : Cr.program =
        case step of
          StepDef (slot, rhsStx) =>
            let
              val res = Ex.expand (!(#expandEnv ee), [rhsStx])
              val () = #expandEnv ee := #env res
              val p0 = #program res
              val gs = (evalDynLib, slot, "top") :: #globals p0
              val prog1 : Cr.program = {
                globals = gs,
                init = Cr.SetGlobal (evalDynLib, slot, #init p0)
              }
            in
              AC.convertProgram (LR.fixProgram prog1)
            end
        | StepForm formStx =>
            let
              val res = Ex.expand (!(#expandEnv ee), [formStx])
              val () = #expandEnv ee := #env res
            in
              AC.convertProgram (LR.fixProgram (#program res))
            end

      fun runSteps ([], lastVal : V.scm_val) : unit = k lastVal
        | runSteps (step :: rest, _) : unit =
            let
              val conv = compileStep step
              fun nextK v = runSteps (rest, v)
              val outOpt =
                withTopK (nextK, fn () =>
                  SOME (I.loadProgram (vm, conv)) handle BridgeEscaped => NONE)
            in
              case outOpt of
                NONE => ()
              | SOME out => dispatchOutcome (out, nextK)
            end

      val steps = collectSteps (stxs, [])
    in
      if null steps then k V.Void
      else runSteps (steps, V.Void)
    end
    handle Ex.ExpandError (sp, msg) =>
             C.raiseNonContinuable (R.makeIoError (R.rtdSyntax, "eval", Ex.formatError (sp, msg), []), k)
         | CL.LintError msg =>
             C.raiseNonContinuable (R.makeRuntimeError ("eval", "core lint error: " ^ msg, []), k)

  (* ---- Hook implementations ---- *)

  and evalCpsImpl (args : V.scm_val vector) : unit =
    let
      val n = Vector.length args
    in
      if n < 2 orelse n > 3 then ()
      else
        let
          val k = extractK (Vector.sub (args, 0))
          val exprVal = Vector.sub (args, 1)
          val envRes =
            if n = 2 then SOME (getInteractionEnv ())
            else
              case Vector.sub (args, 2) of
                V.Env (EvalEnvExn ee) => SOME ee
              | other =>
                  (C.raiseNonContinuable (
                     R.makeAssertionError ("eval", "expected environment specifier", [other]), k);
                   NONE)
        in
          case envRes of
            NONE => ()
          | SOME ee =>
              let
                val datum = valToDatum exprVal
                val stx = Stx.fromDatum datum
              in
                evalStxsCps (ee, [stx], k)
              end
              handle DatumConvError msg =>
                C.raiseNonContinuable (R.makeAssertionError ("eval", msg, [exprVal]), k)
        end
    end

  and loadCpsImpl (args : V.scm_val vector) : unit =
    let
      val n = Vector.length args
    in
      if n < 2 orelse n > 3 then ()
      else
        let
          val k = extractK (Vector.sub (args, 0))
          val pathVal = Vector.sub (args, 1)
          val envRes =
            if n = 2 then SOME (getInteractionEnv ())
            else
              case Vector.sub (args, 2) of
                V.Env (EvalEnvExn ee) => SOME ee
              | other =>
                  (C.raiseNonContinuable (
                     R.makeAssertionError ("load", "expected environment specifier", [other]), k);
                   NONE)
        in
          case (pathVal, envRes) of
            (V.Str (arr, _), SOME (ee as EvalEnv eRec)) =>
              (let
                 val path = V.strToUtf8 arr
                 val text =
                   let val ins = TextIO.openIn path in
                     TextIO.inputAll ins before TextIO.closeIn ins
                   end
                 val spanned = Rd.readSpanned (#cfg eRec, path, text)
                 val stxs = List.map Stx.fromSpanned spanned
               in
                 evalStxsCps (ee, stxs, fn _ => k V.Void)
               end
               handle IO.Io {name, ...} =>
                        C.raiseNonContinuable (
                          R.makeIoError (R.rtdIoFileDoesNotExist, "load", "cannot read file " ^ name, [pathVal]), k)
                    | Rd.ReadError (sp, msg) =>
                        C.raiseNonContinuable (
                          R.makeIoError (R.rtdSyntax, "load", Rd.formatError (sp, msg), [pathVal]), k))
          | (_, NONE) => ()
          | (other, _) =>
              C.raiseNonContinuable (R.makeAssertionError ("load", "expected filename string", [other]), k)
        end
    end

  and envImpl (args : V.scm_val vector) : V.scm_val =
    let
      val specs = Vector.foldr op:: [] args
      fun specUsesR6rs (V.Pair (ca, _, _)) =
            (case !ca of
               V.Sym (_, "rnrs") => true
             | V.Sym (_, "for") => true
             | V.Sym (_, "only") => true
             | V.Sym (_, "except") => true
             | V.Sym (_, "prefix") => true
             | V.Sym (_, "rename") => true
             | _ => false)
        | specUsesR6rs _ = false
      fun validSpec (v as V.Pair _) =
            (case V.listToSml v of
               SOME (V.Sym _ :: _) => true
             | SOME (V.Pair _ :: _) => true
             | _ => false)
        | validSpec _ = false
      val allValid = List.all validSpec specs
    in
      if not allValid then
        (C.setError (R.makeAssertionError ("environment", "invalid import specification", specs));
         V.Void)
      else
        let
          val std =
            if List.exists specUsesR6rs specs then D.R6rs
            else D.R7rsSmall
          val cfg : D.config = {std = std, phasing = D.Explicit, exts = D.emptyExts}
        in
          V.Env (EvalEnvExn (buildEvalBootEnv (cfg, false, false)))
        end
    end

  and interactionEnvImpl () : V.scm_val =
    V.Env (EvalEnvExn (getInteractionEnv ()))

  and makeReportEnv (nullOnly : bool, who : string, verVal : V.scm_val) : V.scm_val =
    case verVal of
      V.Fix 5 =>
        let val cfg : D.config = {std = D.R5rs, phasing = D.Explicit, exts = D.emptyExts} in
          V.Env (EvalEnvExn (buildEvalBootEnv (cfg, false, nullOnly)))
        end
    | _ =>
        (C.setError (R.makeAssertionError (who, "expected exact integer version 5", [verVal]));
         V.Void)

  (* ---- Bridge entrypoints exported to ScmUnits & install () ---- *)

  fun install () : unit =
    (reportEnvMakerRef := makeReportEnv;
     ScmSupport.evalCpsHook := evalCpsImpl;
     ScmSupport.loadCpsHook := loadCpsImpl;
     ScmSupport.envHook := envImpl;
     ScmSupport.interactionEnvHook := interactionEnvImpl)
end

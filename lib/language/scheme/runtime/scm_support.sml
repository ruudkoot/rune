(* Implements: SCM_SUPPORT *)
structure ScmSupport :> SCM_SUPPORT =
struct
  structure V = ScmVal
  structure N = ScmNum
  structure E = ScmEqual
  structure C = ScmControl
  structure R = ScmRecords
  structure P = ScmPorts
  structure Pr = ScmPrims

  type eval_cps_hook = V.scm_val vector -> unit
  type load_cps_hook = V.scm_val vector -> unit
  type env_hook = V.scm_val vector -> V.scm_val
  type interaction_env_hook = unit -> V.scm_val

  fun extractK (V.Proc p) : V.scm_val -> unit = (fn v => C.callProc1 (p, fn _ => (), v))
    | extractK (V.Cont (V.ContVal (k, _, _, _))) = k
    | extractK _ = (fn _ => ())

  fun defaultEvalStub (args : V.scm_val vector) : unit =
    let
      val msg = "eval/load support layer not linked (bin/rscheme.eval.layer required)"
      val errObj = R.makeRuntimeError ("eval", msg, [])
    in
      if Vector.length args > 0 then
        C.raiseNonContinuable (errObj, extractK (Vector.sub (args, 0)))
      else
        C.setError errObj
    end

  fun defaultEnvStub (_ : V.scm_val vector) : V.scm_val =
    let
      val msg = "eval/load support layer not linked (bin/rscheme.eval.layer required)"
    in
      C.setError (R.makeRuntimeError ("environment", msg, []));
      V.Void
    end

  fun defaultInterEnvStub () : V.scm_val =
    let
      val msg = "eval/load support layer not linked (bin/rscheme.eval.layer required)"
    in
      C.setError (R.makeRuntimeError ("interaction-environment", msg, []));
      V.Void
    end

  val evalCpsHook : (V.scm_val vector -> unit) ref = ref defaultEvalStub
  val loadCpsHook : (V.scm_val vector -> unit) ref = ref defaultEvalStub
  val envHook : (V.scm_val vector -> V.scm_val) ref = ref defaultEnvStub
  val interactionEnvHook : (unit -> V.scm_val) ref = ref defaultInterEnvStub

  (* ---- Lifecycle & error-flag bailout ---- *)

  fun rt_init () : unit =
    (C.reset ();
     P.resetStandardPorts ())

  fun rt_err_flag () : bool = !C.errFlag
  fun rt_err_flag_ref () : bool ref = C.errFlag
  fun rt_err_val () : V.scm_val = !C.errVal
  fun rt_set_err (v : V.scm_val) : unit = C.setError v
  fun rt_clear_err () : unit = C.clearError ()
  fun rt_raise_err (msg : string) : unit =
    C.setError (R.makeRuntimeError ("runtime", msg, []))

  (* ---- Multiple-value side-buffer ---- *)

  datatype mv_carrier = MvCarrier of C.mv_snapshot
  exception ExMvCarrier of mv_carrier

  fun rt_mv_count_ref () : int ref = C.mvCount
  fun rt_mv_buf () : V.scm_val array = C.mvBuf
  fun rt_values_vec (vec : V.scm_val vector) : V.scm_val = C.setValuesVec vec

  fun rt_mv_save (primary : V.scm_val) : V.scm_val =
    V.Env (ExMvCarrier (MvCarrier (C.saveMV primary)))

  fun rt_mv_restore (carrier : V.scm_val) : V.scm_val =
    case carrier of
      V.Env (ExMvCarrier (MvCarrier snap)) => C.restoreMV snap
    | _ => carrier

  (* ---- Values & literals ---- *)

  fun rt_intern_sym (s : string) : V.scm_val = V.internSym s
  fun rt_sym_name (v : V.scm_val) : string = V.symName v
  fun rt_sym_id (v : V.scm_val) : int = V.symId v
  fun rt_make_str (s : string) : V.scm_val = V.makeStr (s, true)
  fun rt_make_imm_str (s : string) : V.scm_val = V.makeStr (s, false)
  fun rt_str_to_utf8 (V.Str (arr, _)) : string = V.strToUtf8 arr
    | rt_str_to_utf8 _ = ""

  fun rt_make_bytevec (vec : Word8Vector.vector) : V.scm_val =
    let
      val arr = Word8Array.array (Word8Vector.length vec, 0w0)
    in
      Word8Array.copyVec {src = vec, dst = arr, di = 0};
      V.Bytevec (arr, false)
    end

  fun rt_make_big (s : string) : V.scm_val =
    let
      val sml = String.map (fn #"-" => #"~" | c => c) s
    in
      case IntInf.fromString sml of
        SOME z => V.intInfToVal z
      | NONE =>
          (C.setError (R.makeAssertionError ("bignum", "invalid integer literal " ^ s, []));
           V.Fix 0)
    end

  fun rt_make_rat (vec : V.scm_val vector) : V.scm_val =
    if Vector.length vec <> 2 then
      (C.setError (R.makeAssertionError ("rat", "expected 2 arguments", [])); V.Fix 0)
    else
      case (Vector.sub (vec, 0), Vector.sub (vec, 1)) of
        (a, b) =>
          let
            fun toZ (V.Fix n) = SOME (IntInf.fromInt n)
              | toZ (V.Big z) = SOME z
              | toZ _ = NONE
          in
            case (toZ a, toZ b) of
              (SOME n, SOME d) =>
                if IntInf.compare (d, IntInf.fromInt 0) = EQUAL then
                  (C.setError (R.makeAssertionError ("rat", "division by zero", [])); V.Fix 0)
                else V.ratToVal (Rational.make (n, d))
            | _ => (C.setError (R.makeAssertionError ("rat", "expected integers", [])); V.Fix 0)
          end

  fun rt_make_comp (vec : V.scm_val vector) : V.scm_val =
    if Vector.length vec <> 2 then
      (C.setError (R.makeAssertionError ("make-rectangular", "expected 2 arguments", [])); V.Fix 0)
    else
      Pr.callPrimDirect ("make-rectangular", [Vector.sub (vec, 0), Vector.sub (vec, 1)])

  fun rt_eqv (vec : V.scm_val vector) : bool =
    Vector.length vec = 2 andalso V.eqv (Vector.sub (vec, 0), Vector.sub (vec, 1))

  fun rt_equal (vec : V.scm_val vector) : bool =
    Vector.length vec = 2 andalso E.equal (Vector.sub (vec, 0), Vector.sub (vec, 1))

  fun rt_lazy_obj_id (v : V.scm_val) : int = V.lazyObjId v

  (* ---- Numeric slow-path & conversion ABI ---- *)

  fun vecToList (vec : V.scm_val vector, start : int) : V.scm_val list =
    let
      fun loop (i, acc) =
        if i < start then acc
        else loop (i - 1, Vector.sub (vec, i) :: acc)
    in
      loop (Vector.length vec - 1, [])
    end

  fun numOpVec (name : string, vec : V.scm_val vector) : V.scm_val =
    Pr.callPrimDirect (name, vecToList (vec, 0))

  fun numPredVec (name : string, vec : V.scm_val vector) : bool =
    case Pr.callPrimDirect (name, vecToList (vec, 0)) of
      V.Bool b => b
    | _ => false

  fun rt_num_add vec = numOpVec ("+", vec)
  fun rt_num_sub vec = numOpVec ("-", vec)
  fun rt_num_mul vec = numOpVec ("*", vec)
  fun rt_num_div vec = numOpVec ("/", vec)
  fun rt_num_eq vec = numPredVec ("=", vec)
  fun rt_num_lt vec = numPredVec ("<", vec)
  fun rt_num_gt vec = numPredVec (">", vec)
  fun rt_num_le vec = numPredVec ("<=", vec)
  fun rt_num_ge vec = numPredVec (">=", vec)
  fun rt_num_to_string vec = numOpVec ("number->string", vec)
  fun rt_string_to_num vec = numOpVec ("string->number", vec)

  (* ---- CPS control ---- *)

  fun rt_reify_cont (k : V.scm_val -> unit) : V.scm_val =
    C.reifyCont k

  fun rt_invoke_cont (vec : V.scm_val vector) : unit =
    if Vector.length vec <> 2 then
      C.setError (R.makeAssertionError ("continuation", "expected 2 arguments", []))
    else
      case Vector.sub (vec, 0) of
        V.Cont c => C.invokeCont (c, Vector.sub (vec, 1))
      | other => C.setError (R.makeAssertionError ("continuation", "expected continuation", [other]))

  fun rt_dynamic_wind (vec : V.scm_val vector) : unit =
    if Vector.length vec <> 4 then ()
    else
      let
        val k = extractK (Vector.sub (vec, 0))
      in
        case (Vector.sub (vec, 1), Vector.sub (vec, 2), Vector.sub (vec, 3)) of
          (V.Proc b, V.Proc t, V.Proc a) => C.dynamicWind (b, t, a, k)
        | _ => C.raiseNonContinuable (R.makeAssertionError ("dynamic-wind", "expected procedures", []), k)
      end

  fun rt_with_exn_handler (vec : V.scm_val vector) : unit =
    if Vector.length vec <> 3 then ()
    else
      let
        val k = extractK (Vector.sub (vec, 0))
      in
        case (Vector.sub (vec, 1), Vector.sub (vec, 2)) of
          (V.Proc h, V.Proc t) => C.withExnHandler (h, t, k)
        | _ => C.raiseNonContinuable (R.makeAssertionError ("with-exception-handler", "expected procedures", []), k)
      end

  fun rt_raise (vec : V.scm_val vector) : unit =
    if Vector.length vec <> 2 then ()
    else C.raiseNonContinuable (Vector.sub (vec, 1), extractK (Vector.sub (vec, 0)))

  fun rt_raise_continuable (vec : V.scm_val vector) : unit =
    if Vector.length vec <> 2 then ()
    else C.raiseContinuable (Vector.sub (vec, 1), extractK (Vector.sub (vec, 0)))

  fun rt_apply_cps (vec : V.scm_val vector) : unit =
    if Vector.length vec < 3 then ()
    else
      let
        val k = extractK (Vector.sub (vec, 0))
      in
        Pr.callPrimCps ("apply", vecToList (vec, 1), k)
      end

  fun rt_force_cps (vec : V.scm_val vector) : unit =
    if Vector.length vec <> 2 then ()
    else C.forcePromiseCps (Vector.sub (vec, 1), extractK (Vector.sub (vec, 0)))

  fun rt_param_make (vec : V.scm_val vector) : unit =
    let
      val n = Vector.length vec
    in
      if n < 2 then ()
      else
        let val k = extractK (Vector.sub (vec, 0)) in
          if n = 2 then C.makeParameter (Vector.sub (vec, 1), NONE, k)
          else
            case Vector.sub (vec, 2) of
              V.Proc conv => C.makeParameter (Vector.sub (vec, 1), SOME conv, k)
            | V.Bool false => C.makeParameter (Vector.sub (vec, 1), NONE, k)
            | other => C.raiseNonContinuable (R.makeAssertionError ("make-parameter", "expected converter procedure", [other]), k)
        end
    end

  fun rt_param_ref (p : V.scm_val) : V.scm_val = C.paramRef p

  fun rt_param_set (vec : V.scm_val vector) : unit =
    if Vector.length vec <> 3 then ()
    else C.paramSetCps (Vector.sub (vec, 1), Vector.sub (vec, 2), extractK (Vector.sub (vec, 0)))

  fun rt_parameterize (vec : V.scm_val vector) : unit =
    if Vector.length vec < 2 then ()
    else
      let
        val k = extractK (Vector.sub (vec, 0))
        val thunkVal = Vector.sub (vec, 1)
        fun collect (i, acc) =
          if i + 1 >= Vector.length vec then List.rev acc
          else collect (i + 2, (Vector.sub (vec, i), Vector.sub (vec, i + 1)) :: acc)
      in
        case thunkVal of
          V.Proc thunk => C.parameterize (collect (2, []), thunk, k)
        | _ => C.raiseNonContinuable (R.makeAssertionError ("parameterize", "expected thunk procedure", [thunkVal]), k)
      end

  (* ---- General primitive dispatch & I/O ---- *)

  fun rt_prim_call (vec : V.scm_val vector) : V.scm_val =
    if Vector.length vec < 1 then
      (C.setError (R.makeAssertionError ("prim", "missing primitive name", [])); V.Void)
    else
      case Vector.sub (vec, 0) of
        V.Sym (_, nm) => Pr.callPrimDirect (nm, vecToList (vec, 1))
      | V.Str (arr, _) => Pr.callPrimDirect (V.strToUtf8 arr, vecToList (vec, 1))
      | other => (C.setError (R.makeAssertionError ("prim", "expected primitive name", [other])); V.Void)

  fun rt_prim_cps (vec : V.scm_val vector) : unit =
    if Vector.length vec < 2 then ()
    else
      let
        val k = extractK (Vector.sub (vec, 0))
      in
        case Vector.sub (vec, 1) of
          V.Sym (_, nm) => Pr.callPrimCps (nm, vecToList (vec, 2), k)
        | V.Str (arr, _) => Pr.callPrimCps (V.strToUtf8 arr, vecToList (vec, 2), k)
        | other => C.raiseNonContinuable (R.makeAssertionError ("prim", "expected primitive name", [other]), k)
      end

  fun rt_write_val (v : V.scm_val) : unit =
    ignore (P.writeValue (P.ModeWrite, v, !P.currentOutputPort))

  fun rt_display_val (v : V.scm_val) : unit =
    ignore (P.writeValue (P.ModeDisplay, v, !P.currentOutputPort))

  fun rt_format_val (v : V.scm_val) : string =
    P.formatValue P.ModeWrite v

  fun rt_flush_ports () : unit =
    (ignore (P.flushOutputPort (!P.currentOutputPort));
     ignore (P.flushOutputPort (!P.currentErrorPort));
     TextIO.flushOut TextIO.stdOut;
     TextIO.flushOut TextIO.stdErr)

  fun rt_exit (v : V.scm_val) : unit =
    let
      val code =
        case v of
          V.Bool false => 1
        | V.Bool true => 0
        | V.Fix n => IntInf.toInt (IntInf.mod (IntInf.fromInt n, IntInf.fromInt 256))
        | V.Big z => IntInf.toInt (IntInf.mod (z, IntInf.fromInt 256))
        | _ => 0
    in
      rt_flush_ports ();
      if code = 0 then OS.Process.exit OS.Process.success
      else if code = 1 then OS.Process.exit OS.Process.failure
      else ((Posix.Process.exit (Word8.fromInt code)) handle _ => OS.Process.exit OS.Process.failure)
    end

  (* ---- Eval / load hooks ---- *)

  fun rt_eval_cps vec = !evalCpsHook vec
  fun rt_load_cps vec = !loadCpsHook vec
  fun rt_environment vec = !envHook vec
  fun rt_interaction_environment () = !interactionEnvHook ()
end

(* Flat monomorphic runtime support ABI for compiled `rscheme` bytecode
   units (`bin/rscheme.support.layer`; docs/plans/language/scheme.md, D7,
   D19-D22, M7, M10).

   Every `rt_*` function in this ABI takes a single non-tuple monomorphic
   argument and returns a single non-tuple monomorphic result so Rune's
   `Workers` pass never alters cross-unit call arities between `-O0`, `-O1`,
   and `-O2`.

   Mutable eval/load dispatch hooks (`evalCpsHook`, `loadCpsHook`, `envHook`,
   `interactionEnvHook`) are initialized to error stubs and bound at startup
   by `ScmEvalBridge` (`M10`) when `bin/rscheme.eval.layer` is linked.

   Area: Languages *)
signature SCM_SUPPORT =
sig
  (* ---- Mutable eval/load dispatch hooks (`M10`) ---- *)

  (* Callback type for runtime `eval` CPS dispatch. *)
  type eval_cps_hook = ScmVal.scm_val vector -> unit

  (* Callback type for runtime `load` CPS dispatch. *)
  type load_cps_hook = ScmVal.scm_val vector -> unit

  (* Callback type for runtime `environment` specifier lookup. *)
  type env_hook = ScmVal.scm_val vector -> ScmVal.scm_val

  (* Callback type for runtime `interaction-environment` lookup. *)
  type interaction_env_hook = unit -> ScmVal.scm_val

  (* Hook cell for CPS `eval` (`!evalCpsHook vec`) once the eval layer is linked. *)
  val evalCpsHook : eval_cps_hook ref

  (* Hook cell for CPS `load` (`!loadCpsHook vec`) once the eval layer is linked. *)
  val loadCpsHook : load_cps_hook ref

  (* Hook cell for `environment` (`!envHook vec`) once the eval layer is linked. *)
  val envHook : env_hook ref

  (* Hook cell for `interaction-environment` (`!interactionEnvHook ()`). *)
  val interactionEnvHook : interaction_env_hook ref

  (* ---- Lifecycle & error-flag bailout (`D19`) ---- *)

  (* `rt_init ()` resets control state and standard ports at program startup. *)
  val rt_init : unit -> unit

  (* `rt_err_flag ()` reads the direct-style error bailout flag. *)
  val rt_err_flag : unit -> bool

  (* `rt_err_flag_ref ()` is the flag's cell, which a unit fetches once and
     then reads directly (mid-proposals M7). *)
  val rt_err_flag_ref : unit -> bool ref

  (* `rt_err_val ()` reads the pending Scheme error condition object. *)
  val rt_err_val : unit -> ScmVal.scm_val

  (* `rt_set_err v` sets the pending error object `v` and marks `errFlag`. *)
  val rt_set_err : ScmVal.scm_val -> unit

  (* `rt_clear_err ()` clears the direct-style error bailout flag and payload. *)
  val rt_clear_err : unit -> unit

  (* `rt_raise_err msg` sets a generic runtime error condition from `msg`. *)
  val rt_raise_err : string -> unit

  (* ---- Value & literal construction helpers ---- *)

  (* `rt_intern_sym s` interns symbol name `s` and returns its canonical `Sym`. *)
  val rt_intern_sym : string -> ScmVal.scm_val

  (* `rt_sym_name v` returns the string name of symbol `v`. *)
  val rt_sym_name : ScmVal.scm_val -> string

  (* `rt_sym_id v` returns the unique interned ID of symbol `v`. *)
  val rt_sym_id : ScmVal.scm_val -> int

  (* `rt_make_str s` decodes UTF-8 `s` into a mutable Scheme string. *)
  val rt_make_str : string -> ScmVal.scm_val

  (* `rt_make_imm_str s` decodes UTF-8 `s` into an immutable literal string. *)
  val rt_make_imm_str : string -> ScmVal.scm_val

  (* `rt_str_to_utf8 v` encodes Scheme string `v` back to a UTF-8 SML string. *)
  val rt_str_to_utf8 : ScmVal.scm_val -> string

  (* `rt_make_bytevec vec` constructs a mutable Scheme bytevector copying `vec`. *)
  val rt_make_bytevec : Word8Vector.vector -> ScmVal.scm_val

  (* `rt_make_big s` parses decimal bignum literal `s` into a `Fix` or `Big`. *)
  val rt_make_big : string -> ScmVal.scm_val

  (* `rt_make_rat vec` builds a reduced exact rational from `#[num, den]`. *)
  val rt_make_rat : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_make_comp vec` builds a complex number from `#[re, im]`. *)
  val rt_make_comp : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_eqv vec` implements Scheme `eqv?` on `#[a, b]`. *)
  val rt_eqv : ScmVal.scm_val vector -> bool

  (* `rt_equal vec` implements cycle-safe Scheme `equal?` on `#[a, b]`. *)
  val rt_equal : ScmVal.scm_val vector -> bool

  (* `rt_lazy_obj_id v` returns the GC-safe monotonic lazy object ID of `v`. *)
  val rt_lazy_obj_id : ScmVal.scm_val -> int

  (* ---- Numeric slow-path & conversion ABI ---- *)

  (* `rt_num_add vec` adds all elements of `vec`. *)
  val rt_num_add : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_num_sub vec` negates or subtracts elements of `vec`. *)
  val rt_num_sub : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_num_mul vec` multiplies all elements of `vec`. *)
  val rt_num_mul : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_num_div vec` computes reciprocal or quotient over `vec`. *)
  val rt_num_div : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_num_eq vec` tests chain numeric equality `=` over `vec`. *)
  val rt_num_eq : ScmVal.scm_val vector -> bool

  (* `rt_num_lt vec` tests strictly increasing `<` over `vec`. *)
  val rt_num_lt : ScmVal.scm_val vector -> bool

  (* `rt_num_gt vec` tests strictly decreasing `>` over `vec`. *)
  val rt_num_gt : ScmVal.scm_val vector -> bool

  (* `rt_num_le vec` tests non-decreasing `<=` over `vec`. *)
  val rt_num_le : ScmVal.scm_val vector -> bool

  (* `rt_num_ge vec` tests non-increasing `>=` over `vec`. *)
  val rt_num_ge : ScmVal.scm_val vector -> bool

  (* `rt_num_to_string vec` runs `number->string` on `#[z]` or `#[z, radix]`. *)
  val rt_num_to_string : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_string_to_num vec` runs `string->number` on `#[s]` or `#[s, radix]`. *)
  val rt_string_to_num : ScmVal.scm_val vector -> ScmVal.scm_val

  (* ---- CPS control, continuations, exceptions, parameters & promises ---- *)

  (* `rt_reify_cont k` captures `k` and current dynamic chains into a `Cont`. *)
  val rt_reify_cont : (ScmVal.scm_val -> unit) -> ScmVal.scm_val

  (* `rt_invoke_cont vec` invokes continuation with `#[cont, arg]`. *)
  val rt_invoke_cont : ScmVal.scm_val vector -> unit

  (* `rt_dynamic_wind vec` runs `dynamic-wind` on `#[k, before, thunk, after]`. *)
  val rt_dynamic_wind : ScmVal.scm_val vector -> unit

  (* `rt_with_exn_handler vec` runs `with-exception-handler` on `#[k, h, thunk]`. *)
  val rt_with_exn_handler : ScmVal.scm_val vector -> unit

  (* `rt_raise vec` raises a non-continuable exception from `#[k, obj]`. *)
  val rt_raise : ScmVal.scm_val vector -> unit

  (* `rt_raise_continuable vec` raises a continuable exception from `#[k, obj]`. *)
  val rt_raise_continuable : ScmVal.scm_val vector -> unit

  (* `rt_apply_cps vec` applies a procedure or continuation via `#[k, fn, args...]`. *)
  val rt_apply_cps : ScmVal.scm_val vector -> unit

  (* `rt_force_cps vec` forces a promise via `#[k, promise]`. *)
  val rt_force_cps : ScmVal.scm_val vector -> unit

  (* `rt_param_make vec` creates a parameter object via `#[k, init, conv?]`. *)
  val rt_param_make : ScmVal.scm_val vector -> unit

  (* `rt_param_ref p` reads the current dynamic binding of parameter `p`. *)
  val rt_param_ref : ScmVal.scm_val -> ScmVal.scm_val

  (* `rt_param_set vec` updates parameter value via `#[k, p, val]`. *)
  val rt_param_set : ScmVal.scm_val vector -> unit

  (* `rt_parameterize vec` dynamically binds pairs and calls thunk via `#[k, thunk, p, v, ...]`. *)
  val rt_parameterize : ScmVal.scm_val vector -> unit

  (* ---- General primitive dispatch, I/O & process exit ---- *)

  (* `rt_prim_call vec` dispatches direct primitive `#[name, args...]`. *)
  val rt_prim_call : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_prim_cps vec` dispatches CPS primitive `#[k, name, args...]`. *)
  val rt_prim_cps : ScmVal.scm_val vector -> unit

  (* `rt_write_val v` writes `v` in `write` mode to current output port. *)
  val rt_write_val : ScmVal.scm_val -> unit

  (* `rt_display_val v` writes `v` in `display` mode to current output port. *)
  val rt_display_val : ScmVal.scm_val -> unit

  (* `rt_format_val v` formats `v` as a `write`-mode string. *)
  val rt_format_val : ScmVal.scm_val -> string

  (* `rt_flush_ports ()` flushes `current-output-port` and `current-error-port`. *)
  val rt_flush_ports : unit -> unit

  (* `rt_exit v` flushes ports and exits the process with status derived from `v`. *)
  val rt_exit : ScmVal.scm_val -> unit

  (* ---- Eval / load bridge entrypoints (`M10`) ---- *)

  (* `rt_eval_cps vec` invokes `!evalCpsHook vec` for runtime `eval`. *)
  val rt_eval_cps : ScmVal.scm_val vector -> unit

  (* `rt_load_cps vec` invokes `!loadCpsHook vec` for runtime `load`. *)
  val rt_load_cps : ScmVal.scm_val vector -> unit

  (* `rt_environment vec` invokes `!envHook vec` for `environment`. *)
  val rt_environment : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_interaction_environment ()` invokes `!interactionEnvHook ()`. *)
  val rt_interaction_environment : unit -> ScmVal.scm_val
end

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

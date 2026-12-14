(* Runtime control state: error-flag bailout (`D19`), `dynamic-wind` winder
   chains, multi-shot `call/cc` LCA rewinding, `with-exception-handler` /
   `raise` / `raise-continuable`, R7RS/SRFI-39 parameters, R7RS iterative
   `delay-force` promises, and specialized `Proc0`..`Proc4`/`ProcN`/`CaseLam`
   dispatch (`D22`) (docs/plans/language/scheme.md, D19-D22, M7).

   Area: Languages *)
signature SCM_CONTROL =
sig
  (* Raised when a Scheme exception escapes past all active `with-exception-handler` frames. *)
  exception ScmUncaught of ScmVal.scm_val

  (* ---- Direct-style error-flag bailout (`D19`) ---- *)

  (* Global error flag checked by fallible direct-style twins. *)
  val errFlag : bool ref

  (* Global error payload set when `errFlag` becomes `true`. *)
  val errVal : ScmVal.scm_val ref

  (* `setError exn` records `exn` in `errVal` and sets `errFlag := true`. *)
  val setError : ScmVal.scm_val -> unit

  (* `clearError ()` clears `errFlag` and resets `errVal` to `Void`. *)
  val clearError : unit -> unit

  (* `takeError ()` clears and returns `SOME exn` if `errFlag` is set, else `NONE`. *)
  val takeError : unit -> ScmVal.scm_val option

  (* `makeSimpleError (who, msg, irritants)` constructs a standard error value. *)
  val makeSimpleError : string * string * ScmVal.scm_val list -> ScmVal.scm_val

  (* ---- Dynamic extent state ---- *)

  (* Active `dynamic-wind` chain (innermost first). *)
  val winders : ScmVal.winder list ref

  (* Active `with-exception-handler` stack (innermost first). *)
  val handlers : ScmVal.proc_val list ref

  (* Active dynamic parameter cells `(paramId, cellRef)`. *)
  val params : (int * ScmVal.scm_val ref) list ref

  (* Handler type invoked on uncaught Scheme exceptions. *)
  type uncaught_hook = ScmVal.scm_val -> unit

  (* Hook invoked on uncaught exceptions (`!uncaughtHook ex`) when `handlers` is empty. *)
  val uncaughtHook : uncaught_hook ref

  (* `reset ()` resets all dynamic chains, error flags, and winder IDs. *)
  val reset : unit -> unit

  (* ---- Procedure & continuation invocation (`D21`, `D22`) ---- *)

  (* `callProc0 (p, k)` invokes `p` with 0 arguments and continuation `k`. *)
  val callProc0 : ScmVal.proc_val * (ScmVal.scm_val -> unit) -> unit

  (* `callProc1 (p, k, a1)` invokes `p` with 1 argument and continuation `k`. *)
  val callProc1 : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val -> unit

  (* `callProc2 (p, k, a1, a2)` invokes `p` with 2 arguments and continuation `k`. *)
  val callProc2 : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val * ScmVal.scm_val -> unit

  (* `callProc3 (p, k, a1, a2, a3)` invokes `p` with 3 arguments and continuation `k`. *)
  val callProc3 : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> unit

  (* `callProc4 (p, k, a1, a2, a3, a4)` invokes `p` with 4 arguments and continuation `k`. *)
  val callProc4 : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> unit

  (* `callProcN (p, k, args)` dispatches `p` on `args` via specialized or packed entry. *)
  val callProcN : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val vector -> unit

  (* `callVal (v, k, args)` invokes Scheme procedure or continuation `v` on `args`. *)
  val callVal : ScmVal.scm_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val vector -> unit

  (* `packValues xs` returns `x` when `xs = [x]`, else `MultiVal (Vector.fromList xs)`. *)
  val packValues : ScmVal.scm_val list -> ScmVal.scm_val

  (* `unpackValues v` unpacks `MultiVal` into its elements or `[v]`. *)
  val unpackValues : ScmVal.scm_val -> ScmVal.scm_val list

  (* ---- Control primitives (`call/cc`, `dynamic-wind`, exceptions, promises, parameters) ---- *)

  (* `reifyCont k` captures the current dynamic extent `(winders, handlers, params)` into `Cont`. *)
  val reifyCont : (ScmVal.scm_val -> unit) -> ScmVal.scm_val

  (* `invokeCont (c, arg)` rewinds winders to the LCA of `!winders` and `c`'s
     winders in CPS, restores `handlers` and `params`, and tail-calls `c.k arg`. *)
  val invokeCont : ScmVal.cont_val * ScmVal.scm_val -> unit

  (* `doWind (targetWinders, doneK)` rewinds `!winders` to `targetWinders` in CPS. *)
  val doWind : ScmVal.winder list * (unit -> unit) -> unit

  (* `dynamicWind (beforeFn, thunk, afterFn, k)` implements Scheme `dynamic-wind` in CPS. *)
  val dynamicWind : ScmVal.proc_val * ScmVal.proc_val * ScmVal.proc_val * (ScmVal.scm_val -> unit) -> unit

  (* `withExnHandler (handler, thunk, k)` implements `with-exception-handler` in CPS. *)
  val withExnHandler : ScmVal.proc_val * ScmVal.proc_val * (ScmVal.scm_val -> unit) -> unit

  (* `raiseNonContinuable (obj, k)` invokes the active exception handler; if it returns,
     raises a secondary non-continuable violation. *)
  val raiseNonContinuable : ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit

  (* `raiseContinuable (obj, k)` invokes the active exception handler, resuming `k`
     if it returns normally. *)
  val raiseContinuable : ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit

  (* `makeParameter (init, convOpt, k)` constructs a parameter object, applying `convOpt` in CPS. *)
  val makeParameter : ScmVal.scm_val * ScmVal.proc_val option * (ScmVal.scm_val -> unit) -> unit

  (* `paramRef p` reads the current dynamic value of parameter `p`. *)
  val paramRef : ScmVal.scm_val -> ScmVal.scm_val

  (* `paramSetCps (p, newVal, k)` updates the active dynamic binding cell of `p` in CPS. *)
  val paramSetCps : ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit

  (* `parameterize (bindings, thunk, k)` dynamically binds `bindings` across `thunk` in CPS. *)
  val parameterize : (ScmVal.scm_val * ScmVal.scm_val) list * ScmVal.proc_val * (ScmVal.scm_val -> unit) -> unit

  (* `forcePromiseCps (p, k)` iteratively forces an R7RS `delay`/`delay-force` promise in CPS. *)
  val forcePromiseCps : ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit
end

(* Implements: SCM_CONTROL *)
structure ScmControl :> SCM_CONTROL =
struct
  structure V = ScmVal

  type uncaught_hook = V.scm_val -> unit

  exception ScmUncaught of V.scm_val

  val errFlag : bool ref = ref false
  val errVal : V.scm_val ref = ref V.Void

  fun setError (v : V.scm_val) : unit =
    (errVal := v; errFlag := true)

  fun clearError () : unit =
    (errFlag := false; errVal := V.Void)

  fun takeError () : V.scm_val option =
    if !errFlag then
      let val v = !errVal in
        errFlag := false;
        errVal := V.Void;
        SOME v
      end
    else NONE

  fun makeSimpleError (who : string, msg : string, irritants : V.scm_val list) : V.scm_val =
    V.smlToListImm [
      V.internSym "error",
      V.internSym who,
      V.makeStr (msg, false),
      V.smlToListImm irritants
    ]

  val winders : V.winder list ref = ref []
  val handlers : V.proc_val list ref = ref []
  val params : (int * V.scm_val ref) list ref = ref []
  val nextWinderId : int ref = ref 1

  val uncaughtHook : (V.scm_val -> unit) ref =
    ref (fn ex => raise ScmUncaught ex)

  fun reset () : unit =
    (clearError ();
     winders := [];
     handlers := [];
     params := [];
     nextWinderId := 1)

  fun freshWinderId () : int =
    let val id = !nextWinderId in
      nextWinderId := id + 1;
      id
    end

  fun packValues ([v] : V.scm_val list) : V.scm_val = v
    | packValues vs = V.MultiVal (Vector.fromList vs)

  fun unpackValues (V.MultiVal vec) = Vector.foldr op:: [] vec
    | unpackValues v = [v]

  (* ---- Exception raising ---- *)

  fun raiseNonContinuable (exObj : V.scm_val, k : V.scm_val -> unit) : unit =
    case !handlers of
      [] => !uncaughtHook exObj
    | h :: rest =>
        (handlers := rest;
         callProc1 (h, fn _ =>
           raiseNonContinuable (
             makeSimpleError ("raise", "exception handler returned from non-continuable raise", [exObj]),
             k),
           exObj))

  and raiseContinuable (exObj : V.scm_val, k : V.scm_val -> unit) : unit =
    case !handlers of
      [] => !uncaughtHook exObj
    | h :: rest =>
        (handlers := rest;
         callProc1 (h, fn res =>
           (handlers := h :: rest;
            k res),
           exObj))

  (* ---- Procedure & continuation invocation ---- *)

  and callProc0 (p : V.proc_val, k : V.scm_val -> unit) : unit =
    case p of
      V.Proc0 f => f k
    | V.ProcN f => f (k, Vector.fromList [])
    | V.CaseLam (p0, _, _, _, _, _) => callProc0 (p0, k)
    | _ =>
        raiseNonContinuable (
          makeSimpleError ("apply", "arity mismatch: expected 0 arguments", []),
          k)

  and callProc1 (p : V.proc_val, k : V.scm_val -> unit, a1 : V.scm_val) : unit =
    case p of
      V.Proc1 f => f (k, a1)
    | V.ProcN f => f (k, Vector.fromList [a1])
    | V.CaseLam (_, p1, _, _, _, _) => callProc1 (p1, k, a1)
    | _ =>
        raiseNonContinuable (
          makeSimpleError ("apply", "arity mismatch: expected 1 argument", [a1]),
          k)

  and callProc2 (p : V.proc_val, k : V.scm_val -> unit, a1 : V.scm_val, a2 : V.scm_val) : unit =
    case p of
      V.Proc2 f => f (k, a1, a2)
    | V.ProcN f => f (k, Vector.fromList [a1, a2])
    | V.CaseLam (_, _, p2, _, _, _) => callProc2 (p2, k, a1, a2)
    | _ =>
        raiseNonContinuable (
          makeSimpleError ("apply", "arity mismatch: expected 2 arguments", [a1, a2]),
          k)

  and callProc3 (p : V.proc_val, k : V.scm_val -> unit, a1 : V.scm_val, a2 : V.scm_val, a3 : V.scm_val) : unit =
    case p of
      V.Proc3 f => f (k, a1, a2, a3)
    | V.ProcN f => f (k, Vector.fromList [a1, a2, a3])
    | V.CaseLam (_, _, _, p3, _, _) => callProc3 (p3, k, a1, a2, a3)
    | _ =>
        raiseNonContinuable (
          makeSimpleError ("apply", "arity mismatch: expected 3 arguments", [a1, a2, a3]),
          k)

  and callProc4 (p : V.proc_val, k : V.scm_val -> unit, a1 : V.scm_val, a2 : V.scm_val, a3 : V.scm_val, a4 : V.scm_val) : unit =
    case p of
      V.Proc4 f => f (k, a1, a2, a3, a4)
    | V.ProcN f => f (k, Vector.fromList [a1, a2, a3, a4])
    | V.CaseLam (_, _, _, _, p4, _) => callProc4 (p4, k, a1, a2, a3, a4)
    | _ =>
        raiseNonContinuable (
          makeSimpleError ("apply", "arity mismatch: expected 4 arguments", [a1, a2, a3, a4]),
          k)

  and callProcN (p : V.proc_val, k : V.scm_val -> unit, args : V.scm_val vector) : unit =
    case Vector.length args of
      0 => callProc0 (p, k)
    | 1 => callProc1 (p, k, Vector.sub (args, 0))
    | 2 => callProc2 (p, k, Vector.sub (args, 0), Vector.sub (args, 1))
    | 3 => callProc3 (p, k, Vector.sub (args, 0), Vector.sub (args, 1), Vector.sub (args, 2))
    | 4 => callProc4 (p, k, Vector.sub (args, 0), Vector.sub (args, 1), Vector.sub (args, 2), Vector.sub (args, 3))
    | _ =>
        case p of
          V.ProcN f => f (k, args)
        | V.CaseLam (_, _, _, _, _, pN) => callProcN (pN, k, args)
        | _ =>
            raiseNonContinuable (
              makeSimpleError ("apply",
                "arity mismatch: got " ^ Int.toString (Vector.length args) ^ " arguments",
                Vector.foldr op:: [] args),
              k)

  and callVal (fnVal : V.scm_val, k : V.scm_val -> unit, args : V.scm_val vector) : unit =
    case fnVal of
      V.Proc p => callProcN (p, k, args)
    | V.Cont c =>
        let
          val arg =
            if Vector.length args = 1 then Vector.sub (args, 0)
            else V.MultiVal args
        in
          invokeCont (c, arg)
        end
    | _ =>
        raiseNonContinuable (
          makeSimpleError ("apply", "attempt to call non-procedure", [fnVal]),
          k)

  (* ---- Dynamic wind & continuation invocation ---- *)

  and doWind (target : V.winder list, doneK : unit -> unit) : unit =
    let
      val curr = !winders
      fun wid (V.Winder (id, _, _)) = id
      fun commonLen (xs, ys) =
        let
          fun loop (a :: ra, b :: rb, acc) =
                if wid a = wid b then loop (ra, rb, acc + 1) else acc
            | loop (_, _, acc) = acc
        in
          loop (List.rev xs, List.rev ys, 0)
        end
      val common = commonLen (curr, target)
      val exits = List.length curr - common
      val enters = List.length target - common
    in
      if exits > 0 then
        case curr of
          (V.Winder (_, _, afterFn)) :: rest =>
            (winders := rest;
             callProc0 (afterFn, fn _ => doWind (target, doneK)))
        | [] => doneK ()
      else if enters > 0 then
        let
          val nextFrame = List.nth (target, enters - 1)
          val V.Winder (_, beforeFn, _) = nextFrame
        in
          callProc0 (beforeFn, fn _ =>
            (winders := nextFrame :: !winders;
             doWind (target, doneK)))
        end
      else
        doneK ()
    end

  and reifyCont (k : V.scm_val -> unit) : V.scm_val =
    V.Cont (V.ContVal (k, !winders, !handlers, !params))

  and invokeCont (V.ContVal (k, targetWinders, targetHandlers, targetParams), arg : V.scm_val) : unit =
    doWind (targetWinders, fn () =>
      (handlers := targetHandlers;
       params := targetParams;
       k arg))

  and dynamicWind (beforeFn : V.proc_val, thunkFn : V.proc_val, afterFn : V.proc_val,
                   k : V.scm_val -> unit) : unit =
    let
      val frame = V.Winder (freshWinderId (), beforeFn, afterFn)
      val savedWinders = !winders
    in
      callProc0 (beforeFn, fn _ =>
        (winders := frame :: savedWinders;
         callProc0 (thunkFn, fn res =>
           (winders := savedWinders;
            callProc0 (afterFn, fn _ => k res)))))
    end

  and withExnHandler (handler : V.proc_val, thunk : V.proc_val, k : V.scm_val -> unit) : unit =
    let
      val oldHandlers = !handlers
    in
      handlers := handler :: oldHandlers;
      callProc0 (thunk, fn res =>
        (handlers := oldHandlers;
         k res))
    end

  (* ---- Parameters (R7RS / SRFI-39) ---- *)

  fun lookupParamCell (id : int, defaultCell : V.scm_val ref) : V.scm_val ref =
    let
      fun go [] = defaultCell
        | go ((pid, cell) :: rest) =
            if pid = id then cell else go rest
    in
      go (!params)
    end

  fun makeParameter (init : V.scm_val, convOpt : V.proc_val option, k : V.scm_val -> unit) : unit =
    let
      val id = V.freshParamId ()
    in
      case convOpt of
        NONE => k (V.Param (id, ref init, NONE))
      | SOME conv =>
          callProc1 (conv, fn converted =>
            k (V.Param (id, ref converted, SOME conv)),
            init)
    end

  fun paramRef (V.Param (id, defaultCell, _)) : V.scm_val =
        !(lookupParamCell (id, defaultCell))
    | paramRef v =
        (setError (makeSimpleError ("parameter-ref", "expected parameter", [v]));
         V.Void)

  fun paramSetCps (V.Param (id, defaultCell, convOpt), newVal : V.scm_val, k : V.scm_val -> unit) : unit =
        let
          val cell = lookupParamCell (id, defaultCell)
        in
          case convOpt of
            NONE => (cell := newVal; k V.Void)
          | SOME conv =>
              callProc1 (conv, fn converted => (cell := converted; k V.Void), newVal)
        end
    | paramSetCps (other, _, k) =
        raiseNonContinuable (makeSimpleError ("parameter-set!", "expected parameter", [other]), k)

  fun parameterize (bindings : (V.scm_val * V.scm_val) list, thunk : V.proc_val, k : V.scm_val -> unit) : unit =
    let
      val savedParams = !params
      fun evalAll ([], acc) =
            let
              val newParams = List.revAppend (acc, savedParams)
            in
              params := newParams;
              dynamicWind (
                V.Proc0 (fn kw => (params := newParams; kw V.Void)),
                thunk,
                V.Proc0 (fn kw => (params := savedParams; kw V.Void)),
                k
              )
            end
        | evalAll ((V.Param (id, _, convOpt), rawVal) :: rest, acc) =
            (case convOpt of
               NONE => evalAll (rest, (id, ref rawVal) :: acc)
             | SOME conv =>
                 callProc1 (conv, fn converted =>
                   evalAll (rest, (id, ref converted) :: acc),
                   rawVal))
        | evalAll ((other, _) :: _, _) =
            raiseNonContinuable (makeSimpleError ("parameterize", "expected parameter object", [other]), k)
    in
      evalAll (bindings, [])
    end

  (* ---- R7RS iterative `delay-force` promises ---- *)

  fun forcePromiseCps (p : V.scm_val, k : V.scm_val -> unit) : unit =
    case p of
      V.Promise r =>
        (case !r of
           V.PromiseDone v => k v
         | V.PromiseLazy thunk =>
             callProc0 (thunk, fn res =>
               case !r of
                 V.PromiseDone v => k v
               | V.PromiseLazy _ =>
                   (case res of
                      V.Promise r2 =>
                        (case !r2 of
                           V.PromiseDone v => (r := V.PromiseDone v; k v)
                         | V.PromiseLazy _ =>
                             (r := !r2;
                              forcePromiseCps (V.Promise r, k)))
                    | _ => (r := V.PromiseDone res; k res))))
    | other => k other
end

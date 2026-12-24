(* Pure functional training/evaluation execution context carrying mode,
   splittable PRNG state, AMP dtype policy, and dynamic `GradScaler`.

   External equivalents: PyTorch torch.cuda.amp.GradScaler and train/eval modes,
   Flax nnx.Rngs, Optax mixed-precision state.

   Area: Machine learning, NLP, and vision *)
signature NN_CONTEXT =
sig
  (* Layer execution mode controlling stochastic layers and normalization statistics. *)
  datatype mode =
      Train  (* Training mode: enables dropout and updates running statistics. *)
    | Eval   (* Evaluation mode: disables dropout and uses stored statistics. *)

  (* Reduced-precision target dtype for automatic mixed precision (AMP). *)
  datatype amp_dtype =
      AmpF16   (* IEEE 754 binary16 (`Float16`). *)
    | AmpBF16  (* Brain floating point 16 (`BFloat16`). *)

  (* Dynamic loss-scaling state for mixed-precision gradient underflow protection. *)
  type grad_scaler = {
    scale : real,          (* Current multiplicative loss scale factor. *)
    growthFactor : real,   (* Factor applied after `growthInterval` finite steps. *)
    backoffFactor : real,  (* Factor applied immediately on `Inf` or `NaN` gradients. *)
    growthInterval : int,  (* Consecutive finite steps required before scaling up. *)
    growthTracker : int    (* Count of consecutive finite steps since last adjustment. *)
  }

  (* Immutable training/evaluation context threading mode, PRNG, AMP, and scaler state. *)
  type t

  (* ---- Context Construction & Accessors ---- *)

  (* `make cfg` constructs a context from explicit mode, PRNG, AMP, and scaler settings.

     Raises: `NnError` with `InvalidArgument` if a provided `grad_scaler` has invalid factors. *)
  val make : {
    mode : mode,
    rng : Random.gen,
    amp : amp_dtype option,
    scaler : grad_scaler option
  } -> t

  (* `train rng` creates a `Train`-mode context with `rng` and no AMP policy. *)
  val train : Random.gen -> t

  (* `eval rng` creates an `Eval`-mode context with `rng` and no AMP policy. *)
  val eval : Random.gen -> t

  (* `withMode m ctx` returns `ctx` updated to mode `m`. *)
  val withMode : mode -> t -> t

  (* `mode ctx` returns the execution mode (`Train` or `Eval`) of `ctx`. *)
  val mode : t -> mode

  (* `isTrain ctx` returns `true` iff `ctx` is in `Train` mode. *)
  val isTrain : t -> bool

  (* `rng ctx` returns the current `Random.gen` carried by `ctx`. *)
  val rng : t -> Random.gen

  (* `splitRng ctx` splits `ctx`'s PRNG into `(childRng, nextCtx)`. *)
  val splitRng : t -> Random.gen * t

  (* `setRng g ctx` replaces `ctx`'s PRNG with `g`. *)
  val setRng : Random.gen -> t -> t

  (* ---- AMP Policy & Dynamic GradScaler ---- *)

  (* `ampDtype ctx` returns the configured AMP reduced-precision dtype, if any. *)
  val ampDtype : t -> amp_dtype option

  (* `withAmp ampOpt scalerOpt ctx` sets the AMP dtype and optional `grad_scaler`.

     Raises: `NnError` with `InvalidArgument` if `scalerOpt` contains invalid parameters. *)
  val withAmp : amp_dtype option -> grad_scaler option -> t -> t

  (* Default `grad_scaler` (`scale = 65536.0`, growth `2.0`, backoff `0.5`, interval `2000`). *)
  val defaultScaler : grad_scaler

  (* `makeScaler cfg` validates and constructs a `grad_scaler` with `growthTracker = 0`.

     Raises: `NnError` with `InvalidArgument` if scale or factors are out of range. *)
  val makeScaler : {
    initScale : real,
    growthFactor : real,
    backoffFactor : real,
    growthInterval : int
  } -> grad_scaler

  (* `scaler ctx` returns the active `grad_scaler` of `ctx`, if any. *)
  val scaler : t -> grad_scaler option

  (* `setScaler scalerOpt ctx` updates the `grad_scaler` of `ctx`.

     Raises: `NnError` with `InvalidArgument` if `scalerOpt` contains invalid parameters. *)
  val setScaler : grad_scaler option -> t -> t

  (* `scaleLoss ctx loss` multiplies `loss` by the active scaler factor when enabled. *)
  val scaleLoss : t -> 'a Autograd.var -> 'a Autograd.var

  (* `unscaleTree ctx grads` unscales `grads` by `1 / scale` and checks finiteness. *)
  val unscaleTree : t -> 'a ParamTree.t -> 'a ParamTree.t * bool

  (* `updateScaler isFinite ctx` updates scale and tracker after a finite or overflow step. *)
  val updateScaler : bool -> t -> t

  (* `stepAmp ctx grads applyFn` unscales `grads`, skips `applyFn` on Inf/NaN, and updates scale. *)
  val stepAmp : t -> 'a ParamTree.t -> ('a ParamTree.t -> 'b) -> 'b option * t
end

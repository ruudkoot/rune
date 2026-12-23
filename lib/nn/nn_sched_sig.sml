(* Pure-functional learning-rate schedules (`int -> real`) and stateful
   `ReduceLROnPlateau` adaptive scheduler.

   External equivalents: PyTorch torch.optim.lr_scheduler,
   Optax schedules (`linear_schedule`, `cosine_decay_schedule`, ...).

   Area: Machine learning, NLP, and vision *)
signature NN_SCHED =
sig
  (* Metric optimization direction for `ReduceLROnPlateau`. *)
  datatype plateau_mode =
      PlateauMin  (* Lower metric values are better (e.g. validation loss). *)
    | PlateauMax  (* Higher metric values are better (e.g. accuracy). *)

  (* Immutable state for `ReduceLROnPlateau`. *)
  type plateau_state

  (* ---- Pure Learning-Rate Schedules ---- *)

  (* `constant lr step` returns constant learning rate `lr`. *)
  val constant : real -> int -> real

  (* `linearWarmup {warmupSteps, baseLr, endLr} step` ramps linearly from `baseLr` to `endLr`.

     Raises: `NnError` with `InvalidArgument` on invalid step count or non-finite rates. *)
  val linearWarmup : {warmupSteps : int, baseLr : real, endLr : real} -> int -> real

  (* `stepLr {stepSize, gamma, baseLr} step` decays `baseLr` by `gamma` every `stepSize` steps.

     Raises: `NnError` with `InvalidArgument` if `stepSize <= 0` or parameters are non-finite. *)
  val stepLr : {stepSize : int, gamma : real, baseLr : real} -> int -> real

  (* `multiStepLr {milestones, gamma, baseLr} step` decays by `gamma` at each milestone passed.

     Raises: `NnError` with `InvalidArgument` if parameters are non-finite. *)
  val multiStepLr : {milestones : int list, gamma : real, baseLr : real} -> int -> real

  (* `exponentialLr {gamma, baseLr} step` evaluates `baseLr * gamma^step`.

     Raises: `NnError` with `InvalidArgument` if parameters are non-finite or `gamma < 0`. *)
  val exponentialLr : {gamma : real, baseLr : real} -> int -> real

  (* `cosineAnnealing {tMax, baseLr, etaMin} step` decays smoothly with cosine annealing.

     Raises: `NnError` with `InvalidArgument` if `tMax <= 0` or rates are non-finite. *)
  val cosineAnnealing : {tMax : int, baseLr : real, etaMin : real} -> int -> real

  (* `cosineWarmup cfg step` linearly warms up then cosine-decays to `minLr`.

     Raises: `NnError` with `InvalidArgument` on invalid step counts or non-finite rates. *)
  val cosineWarmup :
    {warmupSteps : int, totalSteps : int, baseLr : real, minLr : real} -> int -> real

  (* `oneCycle cfg step` implements Smith's 1-cycle learning-rate policy.

     Raises: `NnError` with `InvalidArgument` on invalid counts, factors, or `pctStart`. *)
  val oneCycle :
    {maxLr : real, totalSteps : int, pctStart : real,
     divFactor : real, finalDivFactor : real}
    -> int -> real

  (* ---- Stateful ReduceLROnPlateau ---- *)

  (* `plateauInit cfg` initializes a `ReduceLROnPlateau` tracker.

     Raises: `NnError` with `InvalidArgument` on invalid factor, patience, or rates. *)
  val plateauInit : {
    mode : plateau_mode,
    factor : real,
    patience : int,
    threshold : real,
    minLr : real,
    initLr : real
  } -> plateau_state

  (* `plateauStep metric st` updates `st` with the observed validation `metric`. *)
  val plateauStep : real -> plateau_state -> plateau_state

  (* `plateauLr st` returns the current learning rate of `st`. *)
  val plateauLr : plateau_state -> real
end

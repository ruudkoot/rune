(* Pure-functional Optax-composable gradient transforms, optimizers (`SGD`,
   `Adam`, `AdamW`, `RMSprop`, `Adagrad`, `Adadelta`, `Lion`, `Muon`, `L-BFGS`),
   gradient accumulation, and `ModelEma`.

   External equivalents: Optax (`chain`, `multi_transform`, `adamw`, `lion`, `muon`),
   PyTorch torch.optim.{SGD, AdamW, RMSprop, Adagrad, Adadelta, LBFGS}.

   Area: Machine learning, NLP, and vision *)
signature NN_OPTIM =
sig
  (* Opaque state threaded across optimizer update steps. *)
  type 'a transform_state

  (* Pure functional Optax-style gradient transformation. *)
  type 'a gradient_transform = {
    init : 'a ParamTree.t -> 'a transform_state,
    update : 'a ParamTree.t * 'a ParamTree.t * 'a transform_state
             -> 'a ParamTree.t * 'a transform_state
  }

  (* Opaque state for limited-memory BFGS closure optimization. *)
  type 'a lbfgs_state

  (* Opaque state for exponential moving average (`ModelEma`) of parameters. *)
  type 'a ema_state

  (* ---- Core Transform Application & Combinators ---- *)

  (* `init tx params` initializes the optimizer state for `params`. *)
  val init : 'a gradient_transform -> 'a ParamTree.t -> 'a transform_state

  (* `update tx (grads, params, state)` transforms `grads` and advances `state`. *)
  val update :
    'a gradient_transform
    -> 'a ParamTree.t * 'a ParamTree.t * 'a transform_state
    -> 'a ParamTree.t * 'a transform_state

  (* `applyUpdates (params, updates)` computes elementwise `params + updates`. *)
  val applyUpdates : 'a ParamTree.t * 'a ParamTree.t -> 'a ParamTree.t

  (* `step tx (grads, params, state)` computes updates and returns `(params', state')`. *)
  val step :
    'a gradient_transform
    -> 'a ParamTree.t * 'a ParamTree.t * 'a transform_state
    -> 'a ParamTree.t * 'a transform_state

  (* Identity transform passing gradients through unchanged. *)
  val identity : 'a gradient_transform

  (* `chain txs` composes transforms sequentially from left to right. *)
  val chain : 'a gradient_transform list -> 'a gradient_transform

  (* `scale factor` multiplies every gradient tensor by `factor`.

     Raises: `NnError` with `InvalidArgument` if `factor` is non-finite. *)
  val scale : real -> 'a gradient_transform

  (* `scaleBySchedule sched` multiplies updates by `sched step` and increments `step`. *)
  val scaleBySchedule : (int -> real) -> 'a gradient_transform

  (* `clipByGlobalNorm maxNorm` rescales gradients if global L2 norm exceeds `maxNorm`.

     Raises: `NnError` with `InvalidArgument` if `maxNorm <= 0` or non-finite. *)
  val clipByGlobalNorm : real -> 'a gradient_transform

  (* `clipByValue {min, max}` clamps every gradient element to `[min, max]`.

     Raises: `NnError` with `InvalidArgument` if `min > max` or bounds are non-finite. *)
  val clipByValue : {min : real, max : real} -> 'a gradient_transform

  (* `addDecayedWeights weightDecay` adds `weightDecay * params` to gradients.

     Raises: `NnError` with `InvalidArgument` if `weightDecay` is negative or non-finite. *)
  val addDecayedWeights : real -> 'a gradient_transform

  (* Zeroes out any `NaN` entries in gradient tensors. *)
  val zeroNans : 'a gradient_transform

  (* `multiTransform selector labeledTxs` routes each parameter key to a named transform.

     Raises: `NnError` with `InvalidArgument` if `selector` returns an unknown label. *)
  val multiTransform :
    (string -> string) -> (string * 'a gradient_transform) list -> 'a gradient_transform

  (* `gradAccum {everySteps, inner}` averages `everySteps` micro-batches before stepping `inner`.

     Raises: `NnError` with `InvalidArgument` if `everySteps <= 0`. *)
  val gradAccum :
    {everySteps : int, inner : 'a gradient_transform} -> 'a gradient_transform

  (* ---- Optimizers & Newton-Schulz Orthogonalization ---- *)

  (* `sgd cfg` builds stochastic gradient descent with optional momentum, Nesterov, and weight decay.

     Raises: `NnError` with `InvalidArgument` on invalid hyperparameters. *)
  val sgd :
    {lr : real, momentum : real, dampening : real, nesterov : bool, weightDecay : real}
    -> 'a gradient_transform

  (* `adam cfg` builds Kingma & Ba Adam with bias-corrected moment estimates.

     Raises: `NnError` with `InvalidArgument` on invalid hyperparameters. *)
  val adam :
    {lr : real, beta1 : real, beta2 : real, eps : real, weightDecay : real}
    -> 'a gradient_transform

  (* `adamW cfg` builds Loshchilov & Hutter decoupled weight-decay AdamW.

     Raises: `NnError` with `InvalidArgument` on invalid hyperparameters. *)
  val adamW :
    {lr : real, beta1 : real, beta2 : real, eps : real, weightDecay : real}
    -> 'a gradient_transform

  (* `rmsprop cfg` builds RMSprop with optional centering, momentum, and weight decay.

     Raises: `NnError` with `InvalidArgument` on invalid hyperparameters. *)
  val rmsprop :
    {lr : real, alpha : real, eps : real, momentum : real,
     weightDecay : real, centered : bool}
    -> 'a gradient_transform

  (* `adagrad cfg` builds Adagrad with optional learning-rate decay and weight decay.

     Raises: `NnError` with `InvalidArgument` on invalid hyperparameters. *)
  val adagrad :
    {lr : real, lrDecay : real, weightDecay : real, eps : real, initialAccum : real}
    -> 'a gradient_transform

  (* `adadelta cfg` builds Adadelta running squared-gradient and squared-delta optimizer.

     Raises: `NnError` with `InvalidArgument` on invalid hyperparameters. *)
  val adadelta :
    {lr : real, rho : real, eps : real, weightDecay : real}
    -> 'a gradient_transform

  (* `lion cfg` builds Chen et al. EvoLved Sign Momentum (`Lion`) optimizer.

     Raises: `NnError` with `InvalidArgument` on invalid hyperparameters. *)
  val lion :
    {lr : real, beta1 : real, beta2 : real, weightDecay : real}
    -> 'a gradient_transform

  (* `newtonSchulz5 steps mat` runs `steps` quintic Newton-Schulz orthogonalization steps on 2-D `mat`.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val newtonSchulz5 : int -> 'a Tensor.t -> 'a Tensor.t

  (* `muon cfg` builds the Muon optimizer (Nesterov momentum + Newton-Schulz on 2-D weights).

     Falls back to Nesterov momentum for non-2-D tensors.

     Raises: `NnError` with `InvalidArgument` on invalid hyperparameters. *)
  val muon :
    {lr : real, momentum : real, nesterov : bool, nsSteps : int, weightDecay : real}
    -> 'a gradient_transform

  (* ---- Closure-Based L-BFGS ---- *)

  (* `lbfgsInit cfg params` initializes two-loop L-BFGS curvature history state.

     Raises: `NnError` with `InvalidArgument` if `historySize <= 0` or `lr <= 0`. *)
  val lbfgsInit :
    {historySize : int, lr : real, maxLineSearch : int}
    -> 'a ParamTree.t -> 'a lbfgs_state

  (* `lbfgsStep valueAndGrad (params, state)` runs one L-BFGS step with Armijo line search. *)
  val lbfgsStep :
    ('a ParamTree.t -> 'a Tensor.t * 'a ParamTree.t)
    -> 'a ParamTree.t * 'a lbfgs_state
    -> 'a Tensor.t * 'a ParamTree.t * 'a lbfgs_state

  (* ---- Exponential Moving Average (ModelEma) ---- *)

  (* `emaInit {decay} params` initializes `ModelEma` from initial `params`.

     Raises: `NnError` with `InvalidArgument` if `decay` is outside `[0.0, 1.0)`. *)
  val emaInit : {decay : real} -> 'a ParamTree.t -> 'a ema_state

  (* `emaUpdate params ema` updates the shadow parameters using `params`. *)
  val emaUpdate : 'a ParamTree.t -> 'a ema_state -> 'a ema_state

  (* `emaParams ema` returns the smoothed shadow `ParamTree`. *)
  val emaParams : 'a ema_state -> 'a ParamTree.t
end

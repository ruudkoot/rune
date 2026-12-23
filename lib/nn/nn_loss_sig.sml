(* Numerically stable neural-network loss functions (`MSE`, `L1`, `SmoothL1`,
   `Huber`, `BCE`, `BCEWithLogits`, `NLL`, `CrossEntropy`, `KLDiv`,
   `CosineEmbedding`, `TripletMargin`, `Focal`, and log-space `CTC`).

   External equivalents: PyTorch torch.nn.functional losses / CTCLoss,
   Optax losses, JAX jax.nn.

   Area: Machine learning, NLP, and vision *)
signature NN_LOSS =
sig
  (* Reduction mode applied to per-element or per-sample losses. *)
  datatype reduction =
      Mean         (* Return the arithmetic mean of reduced elements. *)
    | Sum          (* Return the sum of reduced elements. *)
    | NoReduction  (* Return unreduced per-element or per-sample losses. *)

  (* ---- Regression & Binary Losses ---- *)

  (* `mse red (pred, target)` computes squared error `(pred - target)^2`.

     Raises: `NnError` with `ShapeMismatch` or `DtypeMismatch`. *)
  val mse : reduction -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var

  (* `l1 red (pred, target)` computes absolute error `|pred - target|`.

     Raises: `NnError` with `ShapeMismatch` or `DtypeMismatch`. *)
  val l1 : reduction -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var

  (* `smoothL1 {beta, reduction} (pred, target)` computes quadratic-to-linear L1 loss.

     Raises: `NnError` with `InvalidArgument`, `ShapeMismatch`, or `DtypeMismatch`. *)
  val smoothL1 :
    {beta : real, reduction : reduction}
    -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var

  (* `huber {delta, reduction} (pred, target)` computes Huber robust regression loss.

     Raises: `NnError` with `InvalidArgument`, `ShapeMismatch`, or `DtypeMismatch`. *)
  val huber :
    {delta : real, reduction : reduction}
    -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var

  (* `bce red (probs, target)` computes binary cross-entropy on probabilities in `[0, 1]`.

     Raises: `NnError` with `ShapeMismatch` or `DtypeMismatch`. *)
  val bce : reduction -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var

  (* `bceWithLogits {posWeight, reduction} (logits, target)` computes stable BCE from logits.

     Raises: `NnError` with `ShapeMismatch` or `DtypeMismatch`. *)
  val bceWithLogits :
    {posWeight : 'a Tensor.t option, reduction : reduction}
    -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var

  (* ---- Classification, Divergence, Metric & Sequence Losses ---- *)

  (* `nll opts (logProbs, targets)` computes negative log-likelihood over class axis `1` (or `0`).

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val nll :
    {ignoreIndex : int option, weight : 'a Tensor.t option, reduction : reduction}
    -> 'a Autograd.var * Tensor.i64 -> 'a Autograd.var

  (* `crossEntropy opts (logits, targets)` computes softmax cross-entropy with label smoothing.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val crossEntropy :
    {labelSmoothing : real, ignoreIndex : int option,
     classWeights : 'a Tensor.t option, reduction : reduction}
    -> 'a Autograd.var * Tensor.i64 -> 'a Autograd.var

  (* `klDiv {logTarget, reduction} (inputLogProbs, target)` computes KL divergence.

     Raises: `NnError` with `ShapeMismatch` or `DtypeMismatch`. *)
  val klDiv :
    {logTarget : bool, reduction : reduction}
    -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var

  (* `cosineEmbedding {margin, reduction} args` computes cosine similarity embedding loss.

     `target` entries must be `1.0` (similar) or `-1.0` (dissimilar).

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val cosineEmbedding :
    {margin : real, reduction : reduction}
    -> {x1 : 'a Autograd.var, x2 : 'a Autograd.var, target : 'a Tensor.t}
    -> 'a Autograd.var

  (* `tripletMargin opts args` computes `max(0, d(a, p) - d(a, n) + margin)`.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val tripletMargin :
    {margin : real, p : real, eps : real, swap : bool, reduction : reduction}
    -> {anchor : 'a Autograd.var, positive : 'a Autograd.var, negative : 'a Autograd.var}
    -> 'a Autograd.var

  (* `focal {alpha, gamma, reduction} (logits, targets)` computes Lin et al. focal loss.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val focal :
    {alpha : real option, gamma : real, reduction : reduction}
    -> 'a Autograd.var * Tensor.i64 -> 'a Autograd.var

  (* `ctc opts args` computes exact log-space Connectionist Temporal Classification loss.

     `logProbs` has shape `[T, B, C]`. Runs forward-backward DP in log space
     via `Autograd.customVjp`.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val ctc :
    {blank : int, zeroInfinity : bool, reduction : reduction}
    -> {logProbs : 'a Autograd.var,
        targets : int vector list,
        inputLengths : int vector,
        targetLengths : int vector}
    -> 'a Autograd.var
end

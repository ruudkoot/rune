(* Composable differentiable Bayesian probability models over `Bijector.t` and
   `Autograd.f64` with optional analytic gradients, pointwise log-likelihoods,
   generated quantities, and `brms`-style GLM/GLMM builders.

   Area: Numerical computing and statistics *)
signature BAYES_MODEL =
sig
  (* Named parameter block paired with its unconstrained-to-constrained bijector. *)
  type param_spec = {name : string, bijector : Bijector.t}

  (* Compiled differentiable Bayesian model on unconstrained `R^D`. *)
  type t

  (* ---- Model Construction ---- *)

  (* `build spec` constructs a Bayesian model compiled with `Autograd` and automatic `Bijector` Jacobians.

     Raises: `StatsError.Error` if `params` is empty or has invalid or duplicate names.

     Example: `unconstrainedDim (build {params = [{name = "mu", bijector = Bijector.identity 1}], logProbVar = fn p => LogProb.normal {mu = Autograd.const (Tensor.scalar TensorDtype.f64 0.0), sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)} (p "mu"), pointwiseLogLik = NONE, generated = NONE}) = 1` *)
  val build : {
    params : param_spec list,
    logProbVar : (string -> Autograd.f64) -> Autograd.f64,
    pointwiseLogLik : ((string -> Tensor.f64) -> Tensor.f64) option,
    generated : ((string -> Tensor.f64) * Random.gen -> (string * Tensor.f64) list * Random.gen) option
  } -> t

  (* `buildAnalytic spec` constructs a Bayesian model using a direct unconstrained `(logp, grad)` evaluator.

     Raises: `StatsError.Error` if `params` is empty or has invalid or duplicate names. *)
  val buildAnalytic : {
    params : param_spec list,
    logProbAndGrad : Tensor.f64 -> real * Tensor.f64,
    pointwiseLogLik : ((string -> Tensor.f64) -> Tensor.f64) option
  } -> t

  (* `bayesGlm spec` builds a `brms`-style Bayesian generalized linear model with normal coefficient priors.

     Raises: `StatsError.Error` on invalid/unsupported family/link, non-finite/empty data, shape mismatch, or invalid `priorScale`. *)
  val bayesGlm : {
    family : Glm.family,
    link : Glm.link,
    x : Tensor.f64,
    y : Tensor.f64,
    priorScale : real,
    featureNames : string vector option
  } -> t

  (* `bayesLmer spec` builds a non-centered hierarchical Bayesian generalized linear mixed model.

     Raises: `StatsError.Error` on invalid/unsupported family/link, invalid random specs, non-finite/empty data, or shape mismatch. *)
  val bayesLmer : {
    family : Glm.family,
    link : Glm.link,
    x : Tensor.f64,
    y : Tensor.f64,
    random : MixedEffects.random_spec list,
    priorScale : real,
    featureNames : string vector option
  } -> t

  (* ---- Model Inspection & Evaluation ---- *)

  (* `paramSpecs model` returns the ordered parameter specifications of `model`. *)
  val paramSpecs : t -> param_spec list

  (* `unconstrainedDim model` returns the total unconstrained dimension `D` of `model`. *)
  val unconstrainedDim : t -> int

  (* `evalUnconstrained model u` evaluates total unconstrained log-density `log p(T(u)) + ln |det J_T(u)|` and gradient.

     Raises: `StatsError.Error` on shape mismatch, non-finite `u`, or domain failure. *)
  val evalUnconstrained : t -> Tensor.f64 -> real * Tensor.f64

  (* `constrain model u` transforms unconstrained `[D]` vector `u` into constrained `(name, tensor)` pairs.

     Raises: `StatsError.Error` on shape mismatch, non-finite `u`, or constrained domain failure. *)
  val constrain : t -> Tensor.f64 -> (string * Tensor.f64) list

  (* `unconstrain model named` maps constrained `(name, tensor)` pairs back to an unconstrained `[D]` vector.

     Raises: `StatsError.Error` on missing/duplicate/unknown parameters, shape mismatch, or support violation. *)
  val unconstrain : t -> (string * Tensor.f64) list -> Tensor.f64

  (* `evalPointwiseLogLik model u` evaluates per-observation log-likelihood at unconstrained `u` when defined.

     Raises: `StatsError.Error` on shape mismatch, non-finite `u`, or evaluation failure. *)
  val evalPointwiseLogLik : t -> Tensor.f64 -> Tensor.f64 option

  (* `evalGenerated model (u, gen)` evaluates generated quantities at unconstrained `u` when defined.

     Raises: `StatsError.Error` on shape mismatch, non-finite `u`, or evaluation failure. *)
  val evalGenerated : t -> Tensor.f64 * Random.gen -> ((string * Tensor.f64) list * Random.gen) option
end

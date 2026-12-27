(* Multi-chain Bayesian MCMC samplers: Stan-style windowed multinomial NUTS,
   fixed-step HMC, Haario-Saksman-Tamminen Adaptive MH, block/Metropolis-within-
   Gibbs, Neal Slice, Goodman-Weare Ensemble (`emcee`), and Tempered SMC.

   Area: Numerical computing and statistics *)
signature MCMC =
sig
  (* Mass matrix adaptation structure for Hamiltonian Monte Carlo samplers. *)
  datatype mass_matrix =
      MassIdentity (* Fixed identity mass matrix `M = I`. *)
    | MassDiagonal (* Diagonal mass matrix estimated from warmup sample variances. *)
    | MassDense    (* Full symmetric dense mass matrix estimated via Cholesky of sample covariance. *)

  (* Configuration for the Stan-style multinomial No-U-Turn Sampler (`sampleNuts`). *)
  type nuts_config = {
    nChains : int,
    nWarmup : int,
    nDraws : int,
    thin : int,
    targetAccept : real,
    maxTreeDepth : int,
    initStepSize : real option,
    massMatrix : mass_matrix,
    seed : Word64.word
  }

  (* Per-draw sampler diagnostics matching ArviZ and Stan conventions. *)
  type sample_stats = {
    lp : Tensor.f64,
    divergent : Tensor.mask,
    energy : Tensor.f64,
    treeDepth : Tensor.i64,
    acceptStat : Tensor.f64,
    stepSize : Tensor.f64
  }

  (* Posterior draws, optional pointwise log-likelihood, posterior predictive, and diagnostics. *)
  type inference_data = {
    nChains : int,
    nDraws : int,
    posterior : (string * Tensor.f64) list,
    logLikelihood : Tensor.f64 option,
    posteriorPredictive : (string * Tensor.f64) list,
    sampleStats : sample_stats option
  }

  (* Default NUTS configuration: 4 chains, 1000 warmup, 1000 draws, targetAccept = 0.8, maxTreeDepth = 10, MassDiagonal. *)
  val defaultNutsConfig : nuts_config

  (* `sampleNuts cfg model` runs Stan-style windowed dual-averaging multinomial NUTS across `nChains` chains.

     Raises: `StatsError.Error` on invalid config, resource limit violation, or model evaluation failure.

     Example: `let val m = BayesModel.build {params = [{name = "mu", bijector = Bijector.identity 1}], logProbVar = fn p => LogProb.normal {mu = Autograd.const (Tensor.scalar TensorDtype.f64 0.0), sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)} (p "mu"), pointwiseLogLik = NONE, generated = NONE} val idata = sampleNuts {nChains = 1, nWarmup = 40, nDraws = 40, thin = 1, targetAccept = 0.8, maxTreeDepth = 8, initStepSize = NONE, massMatrix = MassIdentity, seed = 0w1} m in #nDraws idata = 40 end` *)
  val sampleNuts : nuts_config -> BayesModel.t -> inference_data

  (* `sampleHmc cfg model` runs fixed-step symplectic leapfrog HMC with optional warmup adaptation.

     Raises: `StatsError.Error` on invalid config, resource limit violation, or model evaluation failure. *)
  val sampleHmc : {
    nChains : int,
    nWarmup : int,
    nDraws : int,
    stepSize : real,
    nLeapfrog : int,
    massMatrix : mass_matrix,
    seed : Word64.word
  } -> BayesModel.t -> inference_data

  (* `sampleAdaptiveMh cfg model` runs Haario-Saksman-Tamminen adaptive covariance random-walk Metropolis-Hastings.

     Raises: `StatsError.Error` on invalid config, resource limit violation, or model evaluation failure. *)
  val sampleAdaptiveMh : {
    nChains : int,
    nWarmup : int,
    nDraws : int,
    thin : int,
    initScale : real,
    seed : Word64.word
  } -> BayesModel.t -> inference_data

  (* `sampleGibbs cfg` runs multi-chain block Gibbs / Metropolis-within-Gibbs from `init`.

     Raises: `StatsError.Error` on invalid config, empty `blocks`, resource limit violation, or non-finite states. *)
  val sampleGibbs : {
    nChains : int,
    nWarmup : int,
    nDraws : int,
    thin : int,
    blocks : (string * (Tensor.f64 * Random.gen -> Tensor.f64 * Random.gen)) list,
    init : Tensor.f64,
    seed : Word64.word
  } -> inference_data

  (* `sampleSlice cfg model` runs Neal's stepping-out and shrinkage univariate slice sampler across parameters.

     Raises: `StatsError.Error` on invalid config, resource limit violation, or model evaluation failure. *)
  val sampleSlice : {
    nChains : int,
    nWarmup : int,
    nDraws : int,
    width : real,
    maxSteps : int,
    seed : Word64.word
  } -> BayesModel.t -> inference_data

  (* `sampleEnsemble cfg model` runs Goodman-Weare affine-invariant stretch-move ensemble sampling (`emcee`).

     Raises: `StatsError.Error` on invalid config (`stretchA <= 1`), resource limit violation, or initialization failure. *)
  val sampleEnsemble : {
    nWalkers : int,
    nWarmup : int,
    nDraws : int,
    stretchA : real,
    seed : Word64.word
  } -> BayesModel.t -> inference_data

  (* `sampleSmc cfg model` runs adaptive tempered Sequential Monte Carlo with systematic resampling and MH mutation.

     Raises: `StatsError.Error` on invalid config, invalid `paramSpecs`, resource limit violation, or non-finite evaluations. *)
  val sampleSmc : {
    nParticles : int,
    nMhSteps : int,
    essFraction : real,
    seed : Word64.word
  } -> {
    priorSample : Random.gen -> Tensor.f64 * Random.gen,
    priorLogProb : Tensor.f64 -> real,
    logLik : Tensor.f64 -> real,
    paramSpecs : BayesModel.param_spec list
  } -> {
    idata : inference_data,
    logMarginalLik : real,
    temperatures : real vector
  }
end

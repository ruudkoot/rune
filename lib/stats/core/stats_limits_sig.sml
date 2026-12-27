(* Pre-allocation resource bounds for statistical modeling, MCMC, formulas, and
   codecs in `lib/stats*`, following Rune's canonical `<Lib>Limits` convention.

   Area: Numerical computing and statistics

   Equivalents: `TensorLimits`, `SparseLimits`, and `FftLimits` resource guards. *)
signature STATS_LIMITS =
sig
  (* Resource ceilings protecting statistical procedures and codecs against adversarial inputs. *)
  type t = {
    maxSamples : int,       (* Maximum number of observations in a dataset or sample vector. *)
    maxFeatures : int,      (* Maximum number of design-matrix columns or predictor features. *)
    maxGroups : int,        (* Maximum number of grouping levels or clusters. *)
    maxChains : int,        (* Maximum number of parallel MCMC chains. *)
    maxDraws : int,         (* Maximum number of posterior or bootstrap draws per chain. *)
    maxTreeDepth : int,     (* Maximum NUTS/HMC leapfrog binary tree depth. *)
    maxFormulaDepth : int,  (* Maximum nesting depth of Wilkinson/R formula expressions. *)
    maxFormulaTerms : int,  (* Maximum expanded interaction and basis terms in a formula. *)
    maxLag : int,           (* Maximum time-series autocorrelation or VAR lag order. *)
    maxOrder : int,         (* Maximum ARIMA, polynomial, or spline degree/order. *)
    maxIter : int,          (* Maximum solver, IRLS, EM, or optimization iterations. *)
    maxExactStates : int,   (* Maximum state count for exact permutation or dynamic programming tests. *)
    maxBytes : IntInf.int,  (* Maximum serialized model, CSV, or JSON payload byte size. *)
    maxJsonDepth : int      (* Maximum nested JSON object/array depth for model codecs. *)
  }

  (* Default workstation resource limits. *)
  val default : t

  (* Tight resource limits proven safe inside a 16 MiB fixed-heap VM. *)
  val strict : t

  (* Generous limits for trusted large-scale statistical runs. *)
  val unlimited : t

  (* `validate lim` checks that every cap in `lim` is strictly positive.

     Raises: `StatsError.Error` with `StatsError.InvalidConfig` if any cap is `<= 0`.

     Example: `(validate default; true)` *)
  val validate : t -> unit
end

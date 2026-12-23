(* Composable differentiable Bayesian probability models over `Bijector.t` and
   `Autograd.f64` with optional analytic gradients, pointwise log-likelihoods,
   generated quantities, and `brms`-style GLM/GLMM builders.

   Implements: BAYES_MODEL *)
structure BayesModel :> BAYES_MODEL =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure A = Autograd
  structure B = Blas

  type param_spec = {name : string, bijector : Bijector.t}

  type param_entry = {
    name : string,
    bijector : Bijector.t,
    uOffset : int,
    uDim : int,
    cShape : int list
  }

  datatype eval_mode =
      AutogradMode of ((string -> A.f64) -> A.f64)
    | AnalyticMode of (T.f64 -> real * T.f64)

  type t = {
    specs : param_spec list,
    entries : param_entry list,
    blockBij : Bijector.t,
    uDim : int,
    mode : eval_mode,
    pointwiseLogLik : ((string -> T.f64) -> T.f64) option,
    generated : ((string -> T.f64) * Random.gen -> (string * T.f64) list * Random.gen) option
  }

  val lim = StatsError.defaultLimits
  val nan = 0.0 / 0.0
  val halfLn2Pi = 0.5 * Math.ln (2.0 * Math.pi)

  fun translateBoundary (f : unit -> 'a) : 'a =
    f ()
    handle StatsError.Error e => raise StatsError.Error e
         | TensorError.TensorError {code, message} =>
             let
               val sc =
                 case code of
                   TensorError.NonFiniteInput => StatsError.NonFiniteInput
                 | TensorError.ShapeMismatch => StatsError.ShapeMismatch
                 | TensorError.InvalidShape => StatsError.ShapeMismatch
                 | TensorError.BroadcastError => StatsError.ShapeMismatch
                 | TensorError.NotPositiveDefinite => StatsError.SingularMatrix
                 | TensorError.SingularMatrix => StatsError.SingularMatrix
                 | TensorError.LimitExceeded => StatsError.LimitExceeded
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, message)
             end
         | AutogradError.AutogradError {code, message} =>
             let
               val sc =
                 case code of
                   AutogradError.ShapeMismatch => StatsError.ShapeMismatch
                 | AutogradError.NonFiniteGradient => StatsError.NonFiniteInput
                 | AutogradError.DegenerateSpectrum => StatsError.SingularMatrix
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, message)
             end
         | LinAlg.SingularMatrix msg => StatsError.fail (StatsError.SingularMatrix, msg)
         | LinAlg.DimensionMismatch msg => StatsError.fail (StatsError.ShapeMismatch, msg)
         | Dist.DomainError msg => StatsError.fail (StatsError.InvalidDistribution, msg)
         | Domain => StatsError.fail (StatsError.InvalidInput, "numerical domain error")
         | Subscript => StatsError.fail (StatsError.ShapeMismatch, "index out of bounds")
         | Size => StatsError.fail (StatsError.LimitExceeded, "size limit exceeded")

  fun checkFiniteVec (name : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if not (Real.isFinite (RealVector.sub (v, i))) then
          StatsError.fail (StatsError.NonFiniteInput, name ^ " contains NaN or Inf")
        else loop (i + 1)
    in
      loop 0
    end

  fun checkFiniteTensor (name : string, t : T.f64) : RealVector.vector =
    let
      val v = T.toRealVector t
      val () = checkFiniteVec (name, v)
    in
      v
    end

  fun checkUnconstrainedTensor (name : string, expectedDim : int, u : T.f64) : unit =
    case T.shape u of
      [d] =>
        if d <> expectedDim then
          StatsError.fail (StatsError.ShapeMismatch,
            name ^ ": expected shape [" ^ Int.toString expectedDim ^ "], got [" ^ Int.toString d ^ "]")
        else
          ignore (checkFiniteTensor (name, u))
    | shp =>
        let
          fun fmt s = "[" ^ String.concatWith "," (List.map Int.toString s) ^ "]"
        in
          StatsError.fail (StatsError.ShapeMismatch,
            name ^ ": expected 1-D shape [" ^ Int.toString expectedDim ^ "], got " ^ fmt shp)
        end

  fun buildEntries (specs : param_spec list) : Bijector.t * int * param_entry list =
    let
      val pairs = List.map (fn {name, bijector} => (name, bijector)) specs
      val blockBij = Bijector.block pairs
      val totalU = Bijector.unconstrainedDim blockBij
      val () =
        if totalU > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, "BayesModel unconstrained dimension exceeds maxFeatures limit")
        else ()
      fun mk ([], _, acc) = List.rev acc
        | mk ({name, bijector} :: rest, off, acc) =
            let
              val ud = Bijector.unconstrainedDim bijector
              val cShp = Bijector.constrainedShape bijector
              val entry = {
                name = name,
                bijector = bijector,
                uOffset = off,
                uDim = ud,
                cShape = cShp
              }
            in
              mk (rest, off + ud, entry :: acc)
            end
    in
      (blockBij, totalU, mk (specs, 0, []))
    end

  fun build {params : param_spec list,
             logProbVar : (string -> A.f64) -> A.f64,
             pointwiseLogLik : ((string -> T.f64) -> T.f64) option,
             generated : ((string -> T.f64) * Random.gen -> (string * T.f64) list * Random.gen) option} : t =
    translateBoundary (fn () =>
      let
        val (blockBij, totalU, entries) = buildEntries params
      in
        {
          specs = params,
          entries = entries,
          blockBij = blockBij,
          uDim = totalU,
          mode = AutogradMode logProbVar,
          pointwiseLogLik = pointwiseLogLik,
          generated = generated
        }
      end)

  fun buildAnalytic {params : param_spec list,
                     logProbAndGrad : T.f64 -> real * T.f64,
                     pointwiseLogLik : ((string -> T.f64) -> T.f64) option} : t =
    translateBoundary (fn () =>
      let
        val (blockBij, totalU, entries) = buildEntries params
      in
        {
          specs = params,
          entries = entries,
          blockBij = blockBij,
          uDim = totalU,
          mode = AnalyticMode logProbAndGrad,
          pointwiseLogLik = pointwiseLogLik,
          generated = NONE
        }
      end)

  fun paramSpecs (m : t) : param_spec list = #specs m
  fun unconstrainedDim (m : t) : int = #uDim m

  fun lookupIn (pairs : (string * 'a) list) (nm : string) : 'a =
    case List.find (fn (k, _) => k = nm) pairs of
      SOME (_, v) => v
    | NONE => StatsError.fail (StatsError.InvalidInput, "BayesModel: unknown parameter \"" ^ nm ^ "\"")

  fun slice1DVar (v : A.f64, s : int, e : int) : A.f64 =
    A.slice (v, [T.Range {start = SOME s, stop = SOME e, step = NONE}])

  fun slice1DTensor (v : T.f64, s : int, e : int) : T.f64 =
    T.slice (v, [T.Range {start = SOME s, stop = SOME e, step = NONE}])

  fun evalUnconstrained (m : t) (u : T.f64) : real * T.f64 =
    translateBoundary (fn () =>
      let
        val () = checkUnconstrainedTensor ("BayesModel.evalUnconstrained", #uDim m, u)
      in
        case #mode m of
          AutogradMode logProbVar =>
            let
              fun objectiveVar (uVar : A.f64) : A.f64 =
                let
                  fun buildPairs ([], cAcc, ladAcc) = (List.rev cAcc, ladAcc)
                    | buildPairs ((e : param_entry) :: rest, cAcc, ladAcc) =
                        let
                          val ui = slice1DVar (uVar, #uOffset e, #uOffset e + #uDim e)
                          val xi = Bijector.forwardVar (#bijector e) ui
                          val ladi = Bijector.logAbsDetJacobianVar (#bijector e) ui
                        in
                          buildPairs (rest, (#name e, xi) :: cAcc, A.add (ladAcc, ladi))
                        end
                  val (namedVars, totalLad) =
                    buildPairs (#entries m, [], A.const (T.scalar D.f64 0.0))
                  val lpRaw = logProbVar (lookupIn namedVars)
                  val lpScalar =
                    if A.rank lpRaw = 0 then lpRaw
                    else if A.size lpRaw = 1 then A.sum {axes = NONE, keepdims = false} lpRaw
                    else
                      StatsError.fail (StatsError.ShapeMismatch,
                        "BayesModel.logProbVar must return a scalar Autograd.f64")
                in
                  A.add (lpScalar, totalLad)
                end
              val (lpT, gradT) = A.valueAndGrad objectiveVar u
              val lp = T.item lpT
              val gradC = T.contiguous gradT
            in
              (lp, gradC)
            end
        | AnalyticMode f =>
            let
              val (lp, g) = f u
              val () = checkUnconstrainedTensor ("BayesModel.evalUnconstrained.grad", #uDim m, g)
            in
              (lp, T.contiguous g)
            end
      end)

  fun constrain (m : t) (u : T.f64) : (string * T.f64) list =
    translateBoundary (fn () =>
      let
        val () = checkUnconstrainedTensor ("BayesModel.constrain", #uDim m, u)
        fun mapEntry (e : param_entry) =
          let
            val ui = slice1DTensor (u, #uOffset e, #uOffset e + #uDim e)
            val xi = Bijector.forward (#bijector e) ui
          in
            (#name e, xi)
          end
      in
        List.map mapEntry (#entries m)
      end)

  fun unconstrain (m : t) (named : (string * T.f64) list) : T.f64 =
    translateBoundary (fn () =>
      let
        val nExpected = List.length (#entries m)
        fun checkDup ([], seen) = seen
          | checkDup ((nm, _) :: rest, seen) =
              if List.exists (fn s => s = nm) seen then
                StatsError.fail (StatsError.InvalidInput,
                  "BayesModel.unconstrain: duplicate parameter \"" ^ nm ^ "\"")
              else checkDup (rest, nm :: seen)
        val providedNames = checkDup (named, [])
        val () =
          List.app (fn nm =>
            if List.exists (fn (e : param_entry) => #name e = nm) (#entries m) then ()
            else StatsError.fail (StatsError.InvalidInput,
                   "BayesModel.unconstrain: unexpected parameter \"" ^ nm ^ "\"")
          ) providedNames
        val () =
          if List.length providedNames <> nExpected then
            StatsError.fail (StatsError.InvalidInput,
              "BayesModel.unconstrain: missing parameter(s)")
          else ()
        fun invEntry (e : param_entry) : T.f64 =
          let
            val xi = lookupIn named (#name e)
            val ui = Bijector.inverse (#bijector e) xi
          in
            T.reshape (ui, [#uDim e])
          end
        val parts = List.map invEntry (#entries m)
      in
        T.concat {axis = 0} parts
      end)

  fun evalPointwiseLogLik (m : t) (u : T.f64) : T.f64 option =
    translateBoundary (fn () =>
      let
        val () = checkUnconstrainedTensor ("BayesModel.evalPointwiseLogLik", #uDim m, u)
      in
        case #pointwiseLogLik m of
          NONE => NONE
        | SOME f =>
            let
              val cPairs = constrain m u
              val ll = f (lookupIn cPairs)
              val _ = checkFiniteTensor ("BayesModel.pointwiseLogLik", ll)
            in
              SOME (T.contiguous ll)
            end
      end)

  fun evalGenerated (m : t) (u : T.f64, rng : Random.gen)
    : ((string * T.f64) list * Random.gen) option =
    translateBoundary (fn () =>
      let
        val () = checkUnconstrainedTensor ("BayesModel.evalGenerated", #uDim m, u)
      in
        case #generated m of
          NONE => NONE
        | SOME f =>
            let
              val cPairs = constrain m u
              val (outs, rng') = f (lookupIn cPairs, rng)
              val () = List.app (fn (nm, t) => ignore (checkFiniteTensor ("generated." ^ nm, t))) outs
            in
              SOME (outs, rng')
            end
      end)

  (* ---- Shared GLM / GLMM Helper Logic ---- *)

  datatype eff_link =
      ELIdentity
    | ELLog
    | ELLogit
    | ELProbit
    | ELCloglog
    | ELInverse
    | ELInverseSq
    | ELSqrt

  datatype eff_family =
      EFGaussian
    | EFBinomial
    | EFPoisson
    | EFNegBin of real option
    | EFGamma
    | EFInvGaussian
    | EFBeta
    | EFZip
    | EFZinb

  fun resolveFamilyAndLink (fam : Glm.family, lnk : Glm.link) : eff_family * eff_link =
    case fam of
      Glm.FamGaussian =>
        (case lnk of
           Glm.LinkCanonical => (EFGaussian, ELIdentity)
         | Glm.LinkIdentity => (EFGaussian, ELIdentity)
         | Glm.LinkLog => (EFGaussian, ELLog)
         | Glm.LinkInverse => (EFGaussian, ELInverse)
         | _ => StatsError.fail (StatsError.UnsupportedOperation,
                  "bayesGlm/bayesLmer: unsupported link for Gaussian family"))
    | Glm.FamBinomial =>
        (case lnk of
           Glm.LinkCanonical => (EFBinomial, ELLogit)
         | Glm.LinkLogit => (EFBinomial, ELLogit)
         | Glm.LinkProbit => (EFBinomial, ELProbit)
         | Glm.LinkCloglog => (EFBinomial, ELCloglog)
         | Glm.LinkIdentity => (EFBinomial, ELIdentity)
         | _ => StatsError.fail (StatsError.UnsupportedOperation,
                  "bayesGlm/bayesLmer: unsupported link for Binomial family"))
    | Glm.FamPoisson =>
        (case lnk of
           Glm.LinkCanonical => (EFPoisson, ELLog)
         | Glm.LinkLog => (EFPoisson, ELLog)
         | Glm.LinkIdentity => (EFPoisson, ELIdentity)
         | Glm.LinkSqrt => (EFPoisson, ELSqrt)
         | _ => StatsError.fail (StatsError.UnsupportedOperation,
                  "bayesGlm/bayesLmer: unsupported link for Poisson family"))
    | Glm.FamNegBin thOpt =>
        (case thOpt of
           SOME th =>
             if not (Real.isFinite th) orelse th <= 0.0 then
               StatsError.fail (StatsError.InvalidConfig, "FamNegBin theta must be > 0 and finite")
             else ()
         | NONE => ();
         case lnk of
           Glm.LinkCanonical => (EFNegBin thOpt, ELLog)
         | Glm.LinkLog => (EFNegBin thOpt, ELLog)
         | Glm.LinkIdentity => (EFNegBin thOpt, ELIdentity)
         | Glm.LinkSqrt => (EFNegBin thOpt, ELSqrt)
         | _ => StatsError.fail (StatsError.UnsupportedOperation,
                  "bayesGlm/bayesLmer: unsupported link for NegBin family"))
    | Glm.FamGamma =>
        (case lnk of
           Glm.LinkCanonical => (EFGamma, ELInverse)
         | Glm.LinkInverse => (EFGamma, ELInverse)
         | Glm.LinkLog => (EFGamma, ELLog)
         | Glm.LinkIdentity => (EFGamma, ELIdentity)
         | _ => StatsError.fail (StatsError.UnsupportedOperation,
                  "bayesGlm/bayesLmer: unsupported link for Gamma family"))
    | Glm.FamInverseGaussian =>
        (case lnk of
           Glm.LinkCanonical => (EFInvGaussian, ELInverseSq)
         | Glm.LinkInverseSq => (EFInvGaussian, ELInverseSq)
         | Glm.LinkLog => (EFInvGaussian, ELLog)
         | Glm.LinkIdentity => (EFInvGaussian, ELIdentity)
         | Glm.LinkInverse => (EFInvGaussian, ELInverse)
         | _ => StatsError.fail (StatsError.UnsupportedOperation,
                  "bayesGlm/bayesLmer: unsupported link for InverseGaussian family"))
    | Glm.FamBeta =>
        (case lnk of
           Glm.LinkCanonical => (EFBeta, ELLogit)
         | Glm.LinkLogit => (EFBeta, ELLogit)
         | Glm.LinkProbit => (EFBeta, ELProbit)
         | Glm.LinkCloglog => (EFBeta, ELCloglog)
         | _ => StatsError.fail (StatsError.UnsupportedOperation,
                  "bayesGlm/bayesLmer: unsupported link for Beta family"))
    | Glm.FamZeroInflatedPoisson =>
        (case lnk of
           Glm.LinkCanonical => (EFZip, ELLog)
         | Glm.LinkLog => (EFZip, ELLog)
         | _ => StatsError.fail (StatsError.UnsupportedOperation,
                  "bayesGlm/bayesLmer: unsupported link for ZeroInflatedPoisson family"))
    | Glm.FamZeroInflatedNegBin =>
        (case lnk of
           Glm.LinkCanonical => (EFZinb, ELLog)
         | Glm.LinkLog => (EFZinb, ELLog)
         | _ => StatsError.fail (StatsError.UnsupportedOperation,
                  "bayesGlm/bayesLmer: unsupported link for ZeroInflatedNegBin family"))
    | _ =>
        StatsError.fail (StatsError.UnsupportedOperation,
          "bayesGlm/bayesLmer: family does not define a generative Bayesian likelihood")

  fun validateDesignAndY (fam : eff_family, x : T.f64, y : T.f64, priorScale : real,
                          featOpt : string vector option)
    : int * int * T.f64 * T.f64 * string vector option =
    let
      val (n, p) =
        case T.shape x of
          [r, c] => (r, c)
        | _ => StatsError.fail (StatsError.ShapeMismatch, "x must be a 2-D [n, p] tensor")
      val ny =
        case T.shape y of
          [r] => r
        | _ => StatsError.fail (StatsError.ShapeMismatch, "y must be a 1-D [n] tensor")
      val () =
        if n <= 0 orelse p <= 0 then
          StatsError.fail (StatsError.EmptyData, "x and y must be non-empty")
        else if n <> ny then
          StatsError.fail (StatsError.ShapeMismatch, "x row count and y length do not match")
        else if n > #maxSamples lim then
          StatsError.fail (StatsError.LimitExceeded, "n exceeds maxSamples limit")
        else if p > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, "p exceeds maxFeatures limit")
        else if not (Real.isFinite priorScale) orelse priorScale <= 0.0 then
          StatsError.fail (StatsError.InvalidConfig, "priorScale must be finite and > 0")
        else ()
      val _ = checkFiniteTensor ("x", x)
      val yv = checkFiniteTensor ("y", y)
      fun isInt x = Real.abs (x - Real.realRound x) <= 1.0e~12
      val () =
        case fam of
          EFGaussian => ()
        | EFBinomial =>
            RealVector.app (fn v =>
              if Real.abs v <= 1.0e~12 orelse Real.abs (v - 1.0) <= 1.0e~12 then ()
              else StatsError.fail (StatsError.InvalidInput, "Binomial y must be 0 or 1")
            ) yv
        | EFPoisson =>
            RealVector.app (fn v =>
              if isInt v andalso v >= ~1.0e~12 then ()
              else StatsError.fail (StatsError.InvalidInput, "Poisson y must be non-negative integers")
            ) yv
        | EFNegBin _ =>
            RealVector.app (fn v =>
              if isInt v andalso v >= ~1.0e~12 then ()
              else StatsError.fail (StatsError.InvalidInput, "NegBin y must be non-negative integers")
            ) yv
        | EFZip =>
            RealVector.app (fn v =>
              if isInt v andalso v >= ~1.0e~12 then ()
              else StatsError.fail (StatsError.InvalidInput, "ZeroInflatedPoisson y must be non-negative integers")
            ) yv
        | EFZinb =>
            RealVector.app (fn v =>
              if isInt v andalso v >= ~1.0e~12 then ()
              else StatsError.fail (StatsError.InvalidInput, "ZeroInflatedNegBin y must be non-negative integers")
            ) yv
        | EFGamma =>
            RealVector.app (fn v =>
              if v > 0.0 then ()
              else StatsError.fail (StatsError.InvalidInput, "Gamma y must be strictly positive")
            ) yv
        | EFInvGaussian =>
            RealVector.app (fn v =>
              if v > 0.0 then ()
              else StatsError.fail (StatsError.InvalidInput, "InverseGaussian y must be strictly positive")
            ) yv
        | EFBeta =>
            RealVector.app (fn v =>
              if v > 0.0 andalso v < 1.0 then ()
              else StatsError.fail (StatsError.InvalidInput, "Beta y must lie in (0, 1)")
            ) yv
      val () =
        case featOpt of
          NONE => ()
        | SOME fnms =>
            if Vector.length fnms <> p then
              StatsError.fail (StatsError.ShapeMismatch, "featureNames length must equal p")
            else ()
    in
      (n, p, T.contiguous x, T.contiguous y, featOpt)
    end

  fun meanFromEtaVar (lnk : eff_link, eta : A.f64) : A.f64 =
    case lnk of
      ELIdentity => eta
    | ELLog => A.exp eta
    | ELLogit => A.sigmoid eta
    | ELProbit => A.exp (A.logNdtr eta)
    | ELCloglog =>
        let val expEta = A.exp (A.clip {min = SOME ~40.0, max = SOME 30.0} eta)
        in A.sub (A.const (T.scalar D.f64 1.0), A.exp (A.neg expEta)) end
    | ELInverse => A.divOp (A.const (T.scalar D.f64 1.0), eta)
    | ELInverseSq => A.divOp (A.const (T.scalar D.f64 1.0), A.sqrt eta)
    | ELSqrt => A.mul (eta, eta)

  fun meanFromEtaTensor (lnk : eff_link, eta : T.f64) : T.f64 =
    let val ev = T.toRealVector eta
    in
      T.fromRealVector (T.shape eta, RealVector.map (fn z =>
        case lnk of
          ELIdentity => z
        | ELLog => Math.exp z
        | ELLogit => Special.expit z
        | ELProbit => Math.exp (Special.logNdtr z)
        | ELCloglog => 1.0 - Math.exp (~(Math.exp (if z > 30.0 then 30.0 else if z < ~40.0 then ~40.0 else z)))
        | ELInverse => 1.0 / z
        | ELInverseSq => 1.0 / Math.sqrt z
        | ELSqrt => z * z
      ) ev)
    end

  fun scalarC (r : real) : A.f64 = A.const (T.scalar D.f64 r)

  fun familyAuxParams (fam : eff_family) : param_spec list =
    case fam of
      EFGaussian => [{name = "sigma", bijector = Bijector.exp 1}]
    | EFGamma => [{name = "shape", bijector = Bijector.exp 1}]
    | EFInvGaussian => [{name = "lambda", bijector = Bijector.exp 1}]
    | EFBeta => [{name = "phi", bijector = Bijector.exp 1}]
    | EFNegBin NONE => [{name = "theta", bijector = Bijector.exp 1}]
    | EFZip => [{name = "zi_logit", bijector = Bijector.identity 1}]
    | EFZinb => [{name = "zi_logit", bijector = Bijector.identity 1},
                 {name = "theta", bijector = Bijector.exp 1}]
    | _ => []

  fun familyLogProbVar (fam : eff_family, lnk : eff_link, y : T.f64, priorScale : real,
                        eta : A.f64, lookup : string -> A.f64) : A.f64 =
    let
      val yVar = A.const y
      val psVar = scalarC priorScale
      val one = scalarC 1.0
    in
      case fam of
        EFGaussian =>
          let
            val sigma = A.reshape (lookup "sigma", [])
            val mu = meanFromEtaVar (lnk, eta)
            val priorSig = LogProb.halfNormal {sigma = psVar} sigma
            val lik = LogProb.normal {mu = mu, sigma = sigma} yVar
          in
            A.add (priorSig, lik)
          end
      | EFBinomial =>
          (case lnk of
             ELLogit => LogProb.bernoulliLogit {logits = eta} y
           | ELProbit =>
               let
                 val lp1 = A.logNdtr eta
                 val lp0 = A.logNdtr (A.neg eta)
                 val term = A.add (A.mul (yVar, lp1), A.mul (A.sub (one, yVar), lp0))
               in
                 A.sum {axes = NONE, keepdims = false} term
               end
           | ELCloglog =>
               let
                 val expEta = A.exp eta
                 val lp0 = A.neg expEta
                 val lp1 = A.ln (A.sub (one, A.exp lp0))
                 val term = A.add (A.mul (yVar, lp1), A.mul (A.sub (one, yVar), lp0))
               in
                 A.sum {axes = NONE, keepdims = false} term
               end
           | _ =>
               let
                 val mu = meanFromEtaVar (lnk, eta)
                 val term = A.add (A.mul (yVar, A.ln mu),
                                   A.mul (A.sub (one, yVar), A.ln (A.sub (one, mu))))
               in
                 A.sum {axes = NONE, keepdims = false} term
               end)
      | EFPoisson =>
          (case lnk of
             ELLog => LogProb.poissonLog {logRate = eta} y
           | _ =>
               let
                 val mu = meanFromEtaVar (lnk, eta)
                 val logRate = A.ln mu
               in
                 LogProb.poissonLog {logRate = logRate} y
               end)
      | EFNegBin thOpt =>
          let
            val (theta, priorTh) =
              case thOpt of
                SOME th => (scalarC th, scalarC 0.0)
              | NONE =>
                  let val th = A.reshape (lookup "theta", [])
                  in (th, LogProb.halfNormal {sigma = psVar} th) end
            val logMu =
              case lnk of
                ELLog => eta
              | _ => A.ln (meanFromEtaVar (lnk, eta))
            val lik = LogProb.negBinLog {logMu = logMu, alpha = theta} y
          in
            A.add (priorTh, lik)
          end
      | EFGamma =>
          let
            val shape = A.reshape (lookup "shape", [])
            val mu = meanFromEtaVar (lnk, eta)
            val rate = A.divOp (shape, mu)
            val priorSh = LogProb.halfNormal {sigma = psVar} shape
            val lik = LogProb.gamma {shape = shape, rate = rate} yVar
          in
            A.add (priorSh, lik)
          end
      | EFInvGaussian =>
          let
            val lam = A.reshape (lookup "lambda", [])
            val mu = meanFromEtaVar (lnk, eta)
            val priorLam = LogProb.halfNormal {sigma = psVar} lam
            val diff = A.sub (yVar, mu)
            val quad = A.divOp (A.mul (lam, A.mul (diff, diff)),
                                A.mul (A.scale (2.0, A.mul (mu, mu)), yVar))
            val cnst = A.scale (0.5, A.sub (A.ln lam, A.add (scalarC (2.0 * halfLn2Pi),
                                                             A.scale (3.0, A.ln yVar))))
            val lik = A.sum {axes = NONE, keepdims = false} (A.sub (cnst, quad))
          in
            A.add (priorLam, lik)
          end
      | EFBeta =>
          let
            val phi = A.reshape (lookup "phi", [])
            val mu = meanFromEtaVar (lnk, eta)
            val alpha = A.mul (mu, phi)
            val betaP = A.mul (A.sub (one, mu), phi)
            val priorPhi = LogProb.halfNormal {sigma = psVar} phi
            val lik = LogProb.beta {alpha = alpha, beta = betaP} yVar
          in
            A.add (priorPhi, lik)
          end
      | EFZip =>
          let
            val ziLogit = A.reshape (lookup "zi_logit", [])
            val priorZi = LogProb.normal {mu = scalarC 0.0, sigma = psVar} ziLogit
            val logPi = A.neg (A.softplus (A.neg ziLogit))
            val log1mPi = A.neg (A.softplus ziLogit)
            val expEta = A.exp eta
            val zeroMask = T.eq (y, T.zerosLike y)
            val yFact = T.map D.f64 (fn yi => Special.lgamma (yi + 1.0)) y
            val poisLogPmf = A.sub (A.sub (A.mul (yVar, eta), expEta), A.const yFact)
            val logZeroCase = A.logsumexp {axes = SOME [0], keepdims = false}
              (A.stack {axis = 0} [A.broadcastTo (logPi, A.shape yVar), A.add (log1mPi, poisLogPmf)])
            val logPosCase = A.add (log1mPi, poisLogPmf)
            val ll = A.whereOp (zeroMask, logZeroCase, logPosCase)
          in
            A.add (priorZi, A.sum {axes = NONE, keepdims = false} ll)
          end
      | EFZinb =>
          let
            val ziLogit = A.reshape (lookup "zi_logit", [])
            val theta = A.reshape (lookup "theta", [])
            val priorZi = LogProb.normal {mu = scalarC 0.0, sigma = psVar} ziLogit
            val priorTh = LogProb.halfNormal {sigma = psVar} theta
            val logPi = A.neg (A.softplus (A.neg ziLogit))
            val log1mPi = A.neg (A.softplus ziLogit)
            val mu = A.exp eta
            val logTh = A.ln theta
            val logThPlusMu = A.ln (A.add (theta, mu))
            val yFact = T.map D.f64 (fn yi => Special.lgamma (yi + 1.0)) y
            val nbLogPmf = A.add (
              A.sub (A.sub (A.lgamma (A.add (yVar, theta)), A.lgamma theta), A.const yFact),
              A.add (A.mul (theta, A.sub (logTh, logThPlusMu)),
                     A.mul (yVar, A.sub (eta, logThPlusMu))))
            val zeroMask = T.eq (y, T.zerosLike y)
            val logZeroCase = A.logsumexp {axes = SOME [0], keepdims = false}
              (A.stack {axis = 0} [A.broadcastTo (logPi, A.shape yVar), A.add (log1mPi, nbLogPmf)])
            val logPosCase = A.add (log1mPi, nbLogPmf)
            val ll = A.whereOp (zeroMask, logZeroCase, logPosCase)
          in
            A.add (A.add (priorZi, priorTh), A.sum {axes = NONE, keepdims = false} ll)
          end
    end

  fun familyPointwiseLogLik (fam : eff_family, lnk : eff_link, y : T.f64,
                             eta : T.f64, lookup : string -> T.f64) : T.f64 =
    let
      val yv = T.toRealVector y
      val ev = T.toRealVector eta
      val n = RealVector.length yv
      fun getScalar nm = T.item (T.reshape (lookup nm, []))
    in
      T.fromRealVector ([n], RealVector.tabulate (n, fn i =>
        let
          val yi = RealVector.sub (yv, i)
          val zi = RealVector.sub (ev, i)
          val mui =
            case lnk of
              ELIdentity => zi
            | ELLog => Math.exp zi
            | ELLogit => Special.expit zi
            | ELProbit => Math.exp (Special.logNdtr zi)
            | ELCloglog => 1.0 - Math.exp (~(Math.exp (if zi > 30.0 then 30.0 else if zi < ~40.0 then ~40.0 else zi)))
            | ELInverse => 1.0 / zi
            | ELInverseSq => 1.0 / Math.sqrt zi
            | ELSqrt => zi * zi
        in
          case fam of
            EFGaussian =>
              let val sigmaVal = getScalar "sigma"
                  val r = (yi - mui) / sigmaVal
              in ~halfLn2Pi - Math.ln sigmaVal - 0.5 * r * r end
          | EFBinomial =>
              (case lnk of
                 ELLogit =>
                   if yi > 0.5 then ~(Special.log1pexp (~zi)) else ~(Special.log1pexp zi)
               | ELProbit =>
                   if yi > 0.5 then Special.logNdtr zi else Special.logNdtr (~zi)
               | _ =>
                   if yi > 0.5 then Math.ln mui else Math.ln (1.0 - mui))
          | EFPoisson =>
              let val lmu = case lnk of ELLog => zi | _ => Math.ln mui
              in yi * lmu - mui - Special.lgamma (yi + 1.0) end
          | EFNegBin thOpt =>
              let
                val th = case thOpt of SOME v => v | NONE => getScalar "theta"
                val lmu = case lnk of ELLog => zi | _ => Math.ln mui
              in
                Special.lgamma (yi + th) - Special.lgamma th - Special.lgamma (yi + 1.0)
                + th * Math.ln (th / (th + mui)) + yi * (lmu - Math.ln (th + mui))
              end
          | EFGamma =>
              let
                val sh = getScalar "shape"
                val rate = sh / mui
              in
                sh * Math.ln rate - Special.lgamma sh + (sh - 1.0) * Math.ln yi - rate * yi
              end
          | EFInvGaussian =>
              let
                val lam = getScalar "lambda"
                val d = yi - mui
              in
                0.5 * (Math.ln lam - 2.0 * halfLn2Pi - 3.0 * Math.ln yi)
                - lam * d * d / (2.0 * mui * mui * yi)
              end
          | EFBeta =>
              let
                val phi = getScalar "phi"
                val a = mui * phi
                val b = (1.0 - mui) * phi
              in
                (a - 1.0) * Math.ln yi + (b - 1.0) * Math.ln (1.0 - yi) - Special.lbeta (a, b)
              end
          | EFZip =>
              let
                val zil = getScalar "zi_logit"
                val lpi = ~(Special.log1pexp (~zil))
                val l1pi = ~(Special.log1pexp zil)
                val pll = yi * zi - Math.exp zi - Special.lgamma (yi + 1.0)
              in
                if yi <= 0.5 then
                  let val a = lpi
                      val b = l1pi + pll
                      val m = Real.max (a, b)
                  in m + Math.ln (Math.exp (a - m) + Math.exp (b - m)) end
                else l1pi + pll
              end
          | EFZinb =>
              let
                val zil = getScalar "zi_logit"
                val th = getScalar "theta"
                val lpi = ~(Special.log1pexp (~zil))
                val l1pi = ~(Special.log1pexp zil)
                val mu = Math.exp zi
                val nbll = Special.lgamma (yi + th) - Special.lgamma th - Special.lgamma (yi + 1.0)
                           + th * Math.ln (th / (th + mu)) + yi * (zi - Math.ln (th + mu))
              in
                if yi <= 0.5 then
                  let val a = lpi
                      val b = l1pi + nbll
                      val m = Real.max (a, b)
                  in m + Math.ln (Math.exp (a - m) + Math.exp (b - m)) end
                else l1pi + nbll
              end
        end))
    end

  fun buildFixedBetaSpecs (p : int, featOpt : string vector option) : param_spec list =
    case featOpt of
      NONE => [{name = "beta", bijector = Bijector.identity p}]
    | SOME names =>
        List.tabulate (p, fn j => {name = Vector.sub (names, j), bijector = Bijector.identity 1})

  fun collectBetaVar (p : int, featOpt : string vector option, lookup : string -> A.f64) : A.f64 =
    case featOpt of
      NONE => A.reshape (lookup "beta", [p])
    | SOME names =>
        A.concat {axis = 0} (List.tabulate (p, fn j => A.reshape (lookup (Vector.sub (names, j)), [1])))

  fun collectBetaTensor (p : int, featOpt : string vector option, lookup : string -> T.f64) : T.f64 =
    case featOpt of
      NONE => T.reshape (lookup "beta", [p])
    | SOME names =>
        T.concat {axis = 0} (List.tabulate (p, fn j => T.reshape (lookup (Vector.sub (names, j)), [1])))

  fun bayesGlm {family : Glm.family,
                link : Glm.link,
                x : T.f64,
                y : T.f64,
                priorScale : real,
                featureNames : string vector option} : t =
    translateBoundary (fn () =>
      let
        val (fam, lnk) = resolveFamilyAndLink (family, link)
        val (n, p, xC, yC, featOpt) = validateDesignAndY (fam, x, y, priorScale, featureNames)
        val params = buildFixedBetaSpecs (p, featOpt) @ familyAuxParams fam
        val xConst = A.const xC
        val psVar = scalarC priorScale
        fun logProbVar (lookup : string -> A.f64) : A.f64 =
          let
            val beta = collectBetaVar (p, featOpt, lookup)
            val priorBeta = LogProb.normal {mu = scalarC 0.0, sigma = psVar} beta
            val eta = A.reshape (A.matmul (xConst, A.reshape (beta, [p, 1])), [n])
            val famLp = familyLogProbVar (fam, lnk, yC, priorScale, eta, lookup)
          in
            A.add (priorBeta, famLp)
          end
        fun pwLogLik (lookup : string -> T.f64) : T.f64 =
          let
            val beta = collectBetaTensor (p, featOpt, lookup)
            val eta = T.reshape (B.matmul (xC, T.reshape (beta, [p, 1])), [n])
          in
            familyPointwiseLogLik (fam, lnk, yC, eta, lookup)
          end
      in
        build {
          params = params,
          logProbVar = logProbVar,
          pointwiseLogLik = SOME pwLogLik,
          generated = NONE
        }
      end)

  (* ---- Hierarchical Non-Centered `bayesLmer` ---- *)

  type flat_rand_term = {
    termName : string,
    gCount : int,
    qDim : int,
    covStruct : MixedEffects.cov_struct,
    groupIdx : int vector,
    zMat : T.f64
  }

  fun mapGroupIds (n : int, gTensor : T.i64) : int * int vector =
    let
      val gv =
        case T.shape gTensor of
          [r] =>
            if r <> n then StatsError.fail (StatsError.ShapeMismatch, "random group length mismatch")
            else T.toVector gTensor
        | _ => StatsError.fail (StatsError.ShapeMismatch, "random group must be 1-D [n] i64 tensor")
      (* Sort unique Int64 labels for deterministic index mapping. *)
      fun mergeSort xs =
        case xs of
          [] => []
        | [_] => xs
        | _ =>
            let
              val half = List.length xs div 2
              val left = List.take (xs, half)
              val right = List.drop (xs, half)
              fun merge ([], ys) = ys
                | merge (xs, []) = xs
                | merge (x :: xr, y :: yr) =
                    if Int64.< (x, y) then x :: merge (xr, y :: yr)
                    else if x = y then x :: merge (xr, yr)
                    else y :: merge (x :: xr, yr)
            in
              merge (mergeSort left, mergeSort right)
            end
      val sortedUnique = mergeSort (List.tabulate (n, fn i => Vector.sub (gv, i)))
      val uniqVec = Vector.fromList sortedUnique
      val gCount = Vector.length uniqVec
      val () =
        if gCount <= 0 then StatsError.fail (StatsError.EmptyData, "random group must be non-empty")
        else if gCount > #maxGroups lim then
          StatsError.fail (StatsError.LimitExceeded, "random group count exceeds maxGroups limit")
        else ()
      fun bsearch (lo, hi, target) =
        let
          val mid = (lo + hi) div 2
          val v = Vector.sub (uniqVec, mid)
        in
          if v = target then mid
          else if Int64.< (target, v) then bsearch (lo, mid - 1, target)
          else bsearch (mid + 1, hi, target)
        end
      val idxVec = Vector.tabulate (n, fn i => bsearch (0, gCount - 1, Vector.sub (gv, i)))
    in
      (gCount, idxVec)
    end

  fun mapNestedTuples (n : int, gTensors : T.i64 list) : (int * int vector) list =
    let
      val gVecs = List.map (fn gt =>
        case T.shape gt of
          [r] =>
            if r <> n then StatsError.fail (StatsError.ShapeMismatch, "nested group length mismatch")
            else T.toVector gt
        | _ => StatsError.fail (StatsError.ShapeMismatch, "nested group must be 1-D [n] i64 tensor")
      ) gTensors
      fun cmpTuple ([], []) = EQUAL
        | cmpTuple (x :: xs, y :: ys) =
            if Int64.< (x, y) then LESS
            else if Int64.> (x, y) then GREATER
            else cmpTuple (xs, ys)
        | cmpTuple _ = EQUAL
      fun sortUniqueTuples xs =
        case xs of
          [] => []
        | [_] => xs
        | _ =>
            let
              val half = List.length xs div 2
              fun merge ([], ys) = ys
                | merge (xs, []) = xs
                | merge (x :: xr, y :: yr) =
                    (case cmpTuple (x, y) of
                       LESS => x :: merge (xr, y :: yr)
                     | EQUAL => x :: merge (xr, yr)
                     | GREATER => y :: merge (x :: xr, yr))
            in
              merge (sortUniqueTuples (List.take (xs, half)),
                     sortUniqueTuples (List.drop (xs, half)))
            end
      fun levelAt k =
        let
          val prefixVecs = List.take (gVecs, k + 1)
          val rowTuples = List.tabulate (n, fn i => List.map (fn v => Vector.sub (v, i)) prefixVecs)
          val uniqVec = Vector.fromList (sortUniqueTuples rowTuples)
          val gCount = Vector.length uniqVec
          val () =
            if gCount > #maxGroups lim then
              StatsError.fail (StatsError.LimitExceeded, "nested group count exceeds maxGroups limit")
            else ()
          fun bsearch (lo, hi, target) =
            let
              val mid = (lo + hi) div 2
              val v = Vector.sub (uniqVec, mid)
            in
              case cmpTuple (target, v) of
                EQUAL => mid
              | LESS => bsearch (lo, mid - 1, target)
              | GREATER => bsearch (mid + 1, hi, target)
            end
          val tupleVec = Vector.fromList rowTuples
          val idxVec = Vector.tabulate (n, fn i => bsearch (0, gCount - 1, Vector.sub (tupleVec, i)))
        in
          (gCount, idxVec)
        end
    in
      List.tabulate (List.length gVecs, levelAt)
    end

  fun flattenRandomSpecs (n : int, specs : MixedEffects.random_spec list) : flat_rand_term list =
    let
      fun validateZ (zOpt : T.f64 option, slopeNamesOpt : string vector option) : int * T.f64 =
        case zOpt of
          NONE =>
            (case slopeNamesOpt of
               SOME sn =>
                 if Vector.length sn <> 1 then
                   StatsError.fail (StatsError.ShapeMismatch, "slopeNames length mismatch")
                 else ()
             | NONE => ();
             (1, T.ones D.f64 [n, 1]))
        | SOME z =>
            (case T.shape z of
               [rz, q] =>
                 if rz <> n then
                   StatsError.fail (StatsError.ShapeMismatch, "random design z row count mismatch")
                 else if q <= 0 then
                   StatsError.fail (StatsError.InvalidInput, "random design z must have q >= 1 columns")
                 else if q > #maxFeatures lim then
                   StatsError.fail (StatsError.LimitExceeded, "random design z columns exceed limit")
                 else
                   let
                     val _ = checkFiniteTensor ("random.z", z)
                     val () =
                       case slopeNamesOpt of
                         SOME sn =>
                           if Vector.length sn <> q then
                             StatsError.fail (StatsError.ShapeMismatch, "slopeNames length must match q")
                           else ()
                       | NONE => ()
                   in
                     (q, T.contiguous z)
                   end
             | _ => StatsError.fail (StatsError.ShapeMismatch, "random design z must be 2-D [n, q]"))
      fun go [] = []
        | go (spec :: rest) =
            (case spec of
               MixedEffects.RandomIntercept {name, group} =>
                 let
                   val () = if name = "" then StatsError.fail (StatsError.InvalidInput, "random term name cannot be empty") else ()
                   val (gCount, gIdx) = mapGroupIds (n, group)
                 in
                   {termName = name, gCount = gCount, qDim = 1,
                    covStruct = MixedEffects.CovDiag,
                    groupIdx = gIdx, zMat = T.ones D.f64 [n, 1]} :: go rest
                 end
             | MixedEffects.RandomSlope {name, group, z, covStruct, slopeNames} =>
                 let
                   val () = if name = "" then StatsError.fail (StatsError.InvalidInput, "random term name cannot be empty") else ()
                   val (gCount, gIdx) = mapGroupIds (n, group)
                   val (qDim, zMat) = validateZ (SOME z, slopeNames)
                 in
                   {termName = name, gCount = gCount, qDim = qDim,
                    covStruct = covStruct,
                    groupIdx = gIdx, zMat = zMat} :: go rest
                 end
             | MixedEffects.Nested {name, groups, z, covStruct, slopeNames} =>
                 let
                   val () = if name = "" then StatsError.fail (StatsError.InvalidInput, "random term name cannot be empty") else ()
                   val () = if null groups then StatsError.fail (StatsError.InvalidInput, "Nested requires non-empty groups") else ()
                   val (qDim, zMat) = validateZ (z, slopeNames)
                   val levels = mapNestedTuples (n, groups)
                   val mLen = List.length levels
                   val terms =
                     List.tabulate (mLen, fn k =>
                       let
                         val (gCount, gIdx) = List.nth (levels, k)
                         val nm = if mLen = 1 then name else name ^ "_" ^ Int.toString k
                       in
                         {termName = nm, gCount = gCount, qDim = qDim,
                          covStruct = covStruct, groupIdx = gIdx, zMat = zMat}
                       end)
                 in
                   terms @ go rest
                 end
             | MixedEffects.Crossed subSpecs =>
                 go subSpecs @ go rest)
    in
      go specs
    end

  fun ar1CorrCholVar (q : int, rho : A.f64) : A.f64 =
    let
      val r = A.reshape (rho, [1])
      val one = A.const (T.ones D.f64 [1])
      val zero = A.const (T.zeros D.f64 [1])
      val s = A.sqrt (A.sub (one, A.mul (r, r)))
      fun powR k =
        if k = 0 then one
        else if k = 1 then r
        else A.mul (r, powR (k - 1))
      fun mkRow i =
        let
          val cols =
            List.tabulate (q, fn j =>
              if j > i then zero
              else if j = 0 then powR i
              else A.mul (powR (i - j), s))
        in
          A.concat {axis = 0} cols
        end
    in
      A.stack {axis = 0} (List.tabulate (q, mkRow))
    end

  fun ar1CorrCholTensor (q : int, rho : real) : T.f64 =
    let
      val s = Math.sqrt (1.0 - rho * rho)
      fun powR k =
        if k = 0 then 1.0
        else if k = 1 then rho
        else rho * powR (k - 1)
    in
      T.tabulate D.f64 ([q, q], fn [i, j] =>
        if j > i then 0.0
        else if j = 0 then powR i
        else powR (i - j) * s
      | _ => 0.0)
    end

  fun csCorrCholVar (q : int, rho : A.f64) : A.f64 =
    let
      val r = A.reshape (rho, [1])
      val one = A.const (T.ones D.f64 [1])
      val zero = A.const (T.zeros D.f64 [1])
      val arr = Array.array (q * q, zero)
      fun set (i, j, v) = Array.update (arr, i * q + j, v)
      fun get (i, j) = Array.sub (arr, i * q + j)
      val () =
        let
          fun fillCol j =
            if j >= q then ()
            else
              let
                fun sumSq (k, acc) =
                  if k >= j then acc
                  else
                    let val v = get (j, k)
                    in sumSq (k + 1, A.add (acc, A.mul (v, v))) end
                val diagVal =
                  if j = 0 then one
                  else A.sqrt (A.sub (one, sumSq (0, zero)))
                val () = set (j, j, diagVal)
                fun fillBelow i =
                  if i >= q then ()
                  else
                    let
                      fun dot (k, acc) =
                        if k >= j then acc
                        else dot (k + 1, A.add (acc, A.mul (get (i, k), get (j, k))))
                      val v =
                        if j = 0 then r
                        else A.divOp (A.sub (r, dot (0, zero)), diagVal)
                    in
                      set (i, j, v);
                      fillBelow (i + 1)
                    end
              in
                fillBelow (j + 1);
                fillCol (j + 1)
              end
        in
          fillCol 0
        end
    in
      A.stack {axis = 0} (List.tabulate (q, fn i =>
        A.concat {axis = 0} (List.tabulate (q, fn j => get (i, j)))))
    end

  fun csCorrCholTensor (q : int, rho : real) : T.f64 =
    let
      val arr = RealArray.array (q * q, 0.0)
      fun set (i, j, v) = RealArray.update (arr, i * q + j, v)
      fun get (i, j) = RealArray.sub (arr, i * q + j)
      fun fillCol j =
        if j >= q then ()
        else
          let
            fun sumSq (k, acc) =
              if k >= j then acc
              else let val v = get (j, k) in sumSq (k + 1, acc + v * v) end
            val diagVal = if j = 0 then 1.0 else Math.sqrt (1.0 - sumSq (0, 0.0))
            val () = set (j, j, diagVal)
            fun fillBelow i =
              if i >= q then ()
              else
                let
                  fun dot (k, acc) =
                    if k >= j then acc
                    else dot (k + 1, acc + get (i, k) * get (j, k))
                  val v = if j = 0 then rho else (rho - dot (0, 0.0)) / diagVal
                in
                  set (i, j, v);
                  fillBelow (i + 1)
                end
          in
            fillBelow (j + 1);
            fillCol (j + 1)
          end
      val () = fillCol 0
    in
      T.fromRealVector ([q, q], RealArray.vector arr)
    end

  fun bayesLmer {family : Glm.family,
                 link : Glm.link,
                 x : T.f64,
                 y : T.f64,
                 random : MixedEffects.random_spec list,
                 priorScale : real,
                 featureNames : string vector option} : t =
    translateBoundary (fn () =>
      let
        val (fam, lnk) = resolveFamilyAndLink (family, link)
        val (n, p, xC, yC, featOpt) = validateDesignAndY (fam, x, y, priorScale, featureNames)
        val terms = flattenRandomSpecs (n, random)
        fun termSpecs (rt : flat_rand_term) : param_spec list =
          let
            val nm = #termName rt
            val g = #gCount rt
            val q = #qDim rt
            val base = [
              {name = "tau_" ^ nm, bijector = Bijector.exp q},
              {name = "z_" ^ nm, bijector = Bijector.identity (g * q)}
            ]
            val corr =
              if q <= 1 then []
              else
                case #covStruct rt of
                  MixedEffects.CovDiag => []
                | MixedEffects.CovUnstructured =>
                    [{name = "L_corr_" ^ nm, bijector = Bijector.corrCholesky q}]
                | MixedEffects.CovAr1 =>
                    [{name = "rho_" ^ nm, bijector = Bijector.interval (~0.999, 0.999, 1)}]
                | MixedEffects.CovCompoundSym =>
                    let val lo = ~1.0 / Real.fromInt (q - 1) + 1.0e~4
                    in [{name = "rho_" ^ nm, bijector = Bijector.interval (lo, 0.999, 1)}] end
          in
            base @ corr
          end
        val randParams = List.concat (List.map termSpecs terms)
        val params = buildFixedBetaSpecs (p, featOpt) @ familyAuxParams fam @ randParams
        val xConst = A.const xC
        val psVar = scalarC priorScale
        fun termContribAndPriorVar (rt : flat_rand_term, lookup : string -> A.f64) : A.f64 * A.f64 =
          let
            val nm = #termName rt
            val g = #gCount rt
            val q = #qDim rt
            val tau = A.reshape (lookup ("tau_" ^ nm), [q])
            val zVar = A.reshape (lookup ("z_" ^ nm), [g, q])
            val priorTau = LogProb.halfNormal {sigma = psVar} tau
            val priorZ = LogProb.normal {mu = scalarC 0.0, sigma = scalarC 1.0} zVar
            val (bMat, priorCorr) =
              if q = 1 then
                (A.mul (zVar, A.reshape (tau, [1, 1])), scalarC 0.0)
              else
                case #covStruct rt of
                  MixedEffects.CovDiag =>
                    (A.mul (zVar, A.reshape (tau, [1, q])), scalarC 0.0)
                | MixedEffects.CovUnstructured =>
                    let
                      val lCorr = lookup ("L_corr_" ^ nm)
                      val priorL = LogProb.lkjCholesky {eta = 2.0} lCorr
                      val lCov = A.mul (A.reshape (tau, [q, 1]), lCorr)
                      val bm = A.matmul (zVar, A.transpose2d lCov)
                    in
                      (bm, priorL)
                    end
                | MixedEffects.CovAr1 =>
                    let
                      val rho = lookup ("rho_" ^ nm)
                      val priorR = LogProb.normal {mu = scalarC 0.0, sigma = scalarC 1.0} rho
                      val lCorr = ar1CorrCholVar (q, rho)
                      val lCov = A.mul (A.reshape (tau, [q, 1]), lCorr)
                    in
                      (A.matmul (zVar, A.transpose2d lCov), priorR)
                    end
                | MixedEffects.CovCompoundSym =>
                    let
                      val rho = lookup ("rho_" ^ nm)
                      val priorR = LogProb.normal {mu = scalarC 0.0, sigma = scalarC 1.0} rho
                      val lCorr = csCorrCholVar (q, rho)
                      val lCov = A.mul (A.reshape (tau, [q, 1]), lCorr)
                    in
                      (A.matmul (zVar, A.transpose2d lCov), priorR)
                    end
            val bObs = A.indexSelect {axis = 0} (bMat, #groupIdx rt)
            val contrib = A.sum {axes = SOME [1], keepdims = false} (A.mul (A.const (#zMat rt), bObs))
            val totalPrior = A.add (A.add (priorTau, priorZ), priorCorr)
          in
            (contrib, totalPrior)
          end
        fun termContribTensor (rt : flat_rand_term, lookup : string -> T.f64) : T.f64 =
          let
            val nm = #termName rt
            val g = #gCount rt
            val q = #qDim rt
            val tau = T.reshape (lookup ("tau_" ^ nm), [q])
            val zMat = T.reshape (lookup ("z_" ^ nm), [g, q])
            val bMat =
              if q = 1 then
                T.mul (zMat, T.reshape (tau, [1, 1]))
              else
                case #covStruct rt of
                  MixedEffects.CovDiag => T.mul (zMat, T.reshape (tau, [1, q]))
                | MixedEffects.CovUnstructured =>
                    let
                      val lCorr = lookup ("L_corr_" ^ nm)
                      val lCov = T.mul (T.reshape (tau, [q, 1]), lCorr)
                    in
                      B.matmul (zMat, T.transpose2d lCov)
                    end
                | MixedEffects.CovAr1 =>
                    let
                      val rho = T.item (T.reshape (lookup ("rho_" ^ nm), []))
                      val lCorr = ar1CorrCholTensor (q, rho)
                      val lCov = T.mul (T.reshape (tau, [q, 1]), lCorr)
                    in
                      B.matmul (zMat, T.transpose2d lCov)
                    end
                | MixedEffects.CovCompoundSym =>
                    let
                      val rho = T.item (T.reshape (lookup ("rho_" ^ nm), []))
                      val lCorr = csCorrCholTensor (q, rho)
                      val lCov = T.mul (T.reshape (tau, [q, 1]), lCorr)
                    in
                      B.matmul (zMat, T.transpose2d lCov)
                    end
            val bObs = T.indexSelect {axis = 0} (bMat, #groupIdx rt)
          in
            T.sum {axes = SOME [1], keepdims = false} (T.mul (#zMat rt, bObs))
          end
        fun logProbVar (lookup : string -> A.f64) : A.f64 =
          let
            val beta = collectBetaVar (p, featOpt, lookup)
            val priorBeta = LogProb.normal {mu = scalarC 0.0, sigma = psVar} beta
            val etaFixed = A.reshape (A.matmul (xConst, A.reshape (beta, [p, 1])), [n])
            fun accum ([], etaAcc, prAcc) = (etaAcc, prAcc)
              | accum (rt :: rest, etaAcc, prAcc) =
                  let val (c, pr) = termContribAndPriorVar (rt, lookup)
                  in accum (rest, A.add (etaAcc, c), A.add (prAcc, pr)) end
            val (eta, priorRand) = accum (terms, etaFixed, scalarC 0.0)
            val famLp = familyLogProbVar (fam, lnk, yC, priorScale, eta, lookup)
          in
            A.add (A.add (priorBeta, priorRand), famLp)
          end
        fun pwLogLik (lookup : string -> T.f64) : T.f64 =
          let
            val beta = collectBetaTensor (p, featOpt, lookup)
            val etaFixed = T.reshape (B.matmul (xC, T.reshape (beta, [p, 1])), [n])
            val eta = List.foldl (fn (rt, acc) => T.add (acc, termContribTensor (rt, lookup))) etaFixed terms
          in
            familyPointwiseLogLik (fam, lnk, yC, eta, lookup)
          end
      in
        build {
          params = params,
          logProbVar = logProbVar,
          pointwiseLogLik = SOME pwLogLik,
          generated = NONE
        }
      end)
end

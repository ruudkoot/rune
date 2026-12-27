(* libraries: test/unit unicode random math/float stats/core *)
(* Black-box acceptance tests for stats/core additions:
   1. All 8 Dist.discrete_t families: pmf, logPmf, discreteCdf, discreteSf,
      discreteLogCdf, discreteLogSf, discreteQuantile, discreteMean,
      discreteVariance, sampleDiscrete, sampleDiscreteN (determinism, moments,
      invalid parameter StatsError.Error).
   2. All 10 new Dist.t continuous families + logCdf, logSf, sample, sampleN
      (quantile/cdf round-trips, exp(logCdf) = cdf, exp(logSf) = sf,
      deep-tail logCdf/logSf, Random.gen determinism, moments, StatsError.Error). *)
structure StatsCoreDiscreteExtraTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel : real, absTol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun isStatsErr (expected : StatsError.error_code) (ex : exn) : bool =
    case ex of
      StatsError.Error {code, ...} => code = expected
    | _ => false

  val isInvalidDist = isStatsErr StatsError.InvalidDistribution
  val isInvalidInput = isStatsErr StatsError.InvalidInput

  fun sampleMeanVarReal (v : RealVector.vector) : real * real =
    let
      val n = RealVector.length v
      val rn = Real.fromInt n
      fun sumLoop (i, acc) =
        if i >= n then acc
        else sumLoop (i + 1, acc + RealVector.sub (v, i))
      val m = sumLoop (0, 0.0) / rn
      fun varLoop (i, acc) =
        if i >= n then acc
        else
          let val d = RealVector.sub (v, i) - m
          in varLoop (i + 1, acc + d * d) end
    in
      (m, varLoop (0, 0.0) / Real.fromInt (n - 1))
    end

  fun sampleMeanVarInt (v : int vector) : real * real =
    let
      val n = Vector.length v
      val rn = Real.fromInt n
      fun sumLoop (i, acc) =
        if i >= n then acc
        else sumLoop (i + 1, acc + Real.fromInt (Vector.sub (v, i)))
      val m = sumLoop (0, 0.0) / rn
      fun varLoop (i, acc) =
        if i >= n then acc
        else
          let val d = Real.fromInt (Vector.sub (v, i)) - m
          in varLoop (i + 1, acc + d * d) end
    in
      (m, varLoop (0, 0.0) / Real.fromInt (n - 1))
    end

  fun rvEqual (a : RealVector.vector, b : RealVector.vector) : bool =
    RealVector.length a = RealVector.length b
    andalso List.all (fn i => Real.== (RealVector.sub (a, i), RealVector.sub (b, i)))
      (List.tabulate (RealVector.length a, fn i => i))

  fun testDiscreteAllEightFamilies () =
    let
      val families : (string * Dist.discrete_t * int * int * int list * real * real) list = [
        ("Bernoulli(0.35)", Dist.Bernoulli {p = 0.35}, 0, 1, [0, 1], 0.35, 0.35 * 0.65),
        ("Binomial(12, 0.4)", Dist.Binomial {n = 12, p = 0.4}, 0, 12, [0, 3, 5, 12],
          4.8, 12.0 * 0.4 * 0.6),
        ("Poisson(4.2)", Dist.Poisson {lambda = 4.2}, 0, 20, [0, 1, 4, 8], 4.2, 4.2),
        ("Geometric(0.3)", Dist.Geometric {p = 0.3}, 0, 30, [0, 1, 3, 10],
          0.7 / 0.3, 0.7 / (0.3 * 0.3)),
        ("NegBin(3.5, 0.4)", Dist.NegativeBinomial {r = 3.5, p = 0.4}, 0, 40, [0, 2, 5, 12],
          3.5 * 0.6 / 0.4, 3.5 * 0.6 / (0.4 * 0.4)),
        ("Hypergeom(20, 7, 6)", Dist.Hypergeometric {popN = 20, succK = 7, drawsN = 6},
          0, 6, [0, 1, 2, 4, 6],
          6.0 * 7.0 / 20.0,
          6.0 * (7.0 / 20.0) * (13.0 / 20.0) * (14.0 / 19.0)),
        ("DiscreteUniform(-2, 4)", Dist.DiscreteUniform {lo = ~2, hi = 4}, ~2, 4, [~2, 0, 2, 4],
          1.0, (49.0 - 1.0) / 12.0),
        ("Categorical([1,2,5,2])",
          Dist.Categorical {probs = Vector.fromList [1.0, 2.0, 5.0, 2.0]}, 0, 3, [0, 1, 2, 3],
          0.1 * 0.0 + 0.2 * 1.0 + 0.5 * 2.0 + 0.2 * 3.0,
          (0.1 * 0.0 + 0.2 * 1.0 + 0.5 * 4.0 + 0.2 * 9.0) - 1.8 * 1.8)
      ]
      val nSamp = 8000
      val seed = 0wxDEADBEEF12345678
    in
      List.app (fn (name, d, minK, maxFiniteK, ks, expMean, expVar) =>
        let
          val m = Dist.discreteMean d
          val v = Dist.discreteVariance d
          val (s1, g1) = Dist.sampleDiscrete d (Random.fromSeed seed)
          val (s2, _) = Dist.sampleDiscrete d (Random.fromSeed seed)
          val (sNext, _) = Dist.sampleDiscrete d g1
          val (vecA, _) = Dist.sampleDiscreteN d (nSamp, Random.fromSeed seed)
          val (vecB, _) = Dist.sampleDiscreteN d (nSamp, Random.fromSeed seed)
          val (empM, empV) = sampleMeanVarInt vecA
          val seM = Math.sqrt (expVar / Real.fromInt nSamp)
          val outPmf = Dist.pmf d (minK - 1)
          val outLogPmf = Dist.logPmf d (minK - 1)
        in
          check (name ^ " discreteMean", approx (1.0e~12, m, expMean));
          check (name ^ " discreteVariance", approx (1.0e~12, v, expVar));
          check (name ^ " out-of-support pmf=0 & logPmf=-inf",
            Real.== (outPmf, 0.0) andalso not (Real.isFinite outLogPmf) andalso outLogPmf < 0.0);
          List.app (fn k =>
            let
              val p = Dist.pmf d k
              val lp = Dist.logPmf d k
              val c = Dist.discreteCdf d k
              val s = Dist.discreteSf d k
              val lc = Dist.discreteLogCdf d k
              val ls = Dist.discreteLogSf d k
              val cPrev = Dist.discreteCdf d (k - 1)
            in
              check (name ^ " k=" ^ Int.toString k ^ " exp(logPmf)=pmf",
                approxRel (1.0e~12, 1.0e~15, Math.exp lp, p));
              check (name ^ " k=" ^ Int.toString k ^ " cdf + sf = 1",
                approx (1.0e~13, c + s, 1.0));
              check (name ^ " k=" ^ Int.toString k ^ " cdf jump = pmf",
                approx (1.0e~12, c - cPrev, p));
              check (name ^ " k=" ^ Int.toString k ^ " exp(logCdf)=cdf",
                if Real.isFinite lc then approxRel (1.0e~12, 1.0e~15, Math.exp lc, c)
                else approx (1.0e~15, c, 0.0));
              check (name ^ " k=" ^ Int.toString k ^ " exp(logSf)=sf",
                if Real.isFinite ls then approxRel (1.0e~12, 1.0e~15, Math.exp ls, s)
                else approx (1.0e~15, s, 0.0))
            end) ks;
          List.app (fn p =>
            let
              val q = Dist.discreteQuantile d p
              val cq = Dist.discreteCdf d q
              val cqPrev = Dist.discreteCdf d (q - 1)
            in
              check (name ^ " discreteQuantile p=" ^ Real.toString p,
                cq >= p - 1.0e~14 andalso cqPrev < p + 1.0e~14)
            end) [0.05, 0.25, 0.5, 0.75, 0.95];
          check (name ^ " sampleDiscrete determinism & support",
            s1 = s2 andalso s1 >= minK andalso sNext >= minK);
          check (name ^ " sampleDiscreteN determinism & length",
            Vector.length vecA = nSamp andalso vecA = vecB);
          check (name ^ " sampleDiscreteN empirical mean convergence",
            Real.abs (empM - expMean) <= Real.max (0.05, 5.0 * seM));
          check (name ^ " sampleDiscreteN empirical variance convergence",
            approxRel (0.15, 0.05, empV, expVar));
          ignore maxFiniteK
        end) families;

      (* Geometric 0-based convention check *)
      check ("Geometric(0.3) 0-based pmf(0)=0.3, pmf(1)=0.21",
        approx (1.0e~14, Dist.pmf (Dist.Geometric {p = 0.3}) 0, 0.3)
        andalso approx (1.0e~14, Dist.pmf (Dist.Geometric {p = 0.3}) 1, 0.21));

      (* Hypergeometric boundary support: drawsN + succK > popN -> min k > 0 *)
      let
        val hTight = Dist.Hypergeometric {popN = 10, succK = 7, drawsN = 6}
      in
        check ("Hypergeometric min support k=3",
          Real.== (Dist.pmf hTight 2, 0.0) andalso Dist.pmf hTight 3 > 0.0)
      end;

      (* Invalid discrete parameters *)
      Expect.raises ("Bernoulli p=-0.1", isInvalidDist,
        fn () => Dist.pmf (Dist.Bernoulli {p = ~0.1}) 0);
      Expect.raises ("Bernoulli p=1.1", isInvalidDist,
        fn () => Dist.pmf (Dist.Bernoulli {p = 1.1}) 0);
      Expect.raises ("Binomial n=-1", isInvalidDist,
        fn () => Dist.pmf (Dist.Binomial {n = ~1, p = 0.5}) 0);
      Expect.raises ("Poisson lambda=-1", isInvalidDist,
        fn () => Dist.pmf (Dist.Poisson {lambda = ~1.0}) 0);
      Expect.raises ("Geometric p=0", isInvalidDist,
        fn () => Dist.pmf (Dist.Geometric {p = 0.0}) 0);
      Expect.raises ("NegativeBinomial r<=0", isInvalidDist,
        fn () => Dist.pmf (Dist.NegativeBinomial {r = 0.0, p = 0.5}) 0);
      Expect.raises ("Hypergeometric succK > popN", isInvalidDist,
        fn () => Dist.pmf (Dist.Hypergeometric {popN = 5, succK = 6, drawsN = 2}) 1);
      Expect.raises ("DiscreteUniform lo > hi", isInvalidDist,
        fn () => Dist.pmf (Dist.DiscreteUniform {lo = 5, hi = 3}) 4);
      Expect.raises ("Categorical empty probs", isInvalidDist,
        fn () => Dist.pmf (Dist.Categorical {probs = Vector.fromList []}) 0);
      Expect.raises ("Categorical all zero probs", isInvalidDist,
        fn () => Dist.pmf (Dist.Categorical {probs = Vector.fromList [0.0, 0.0]}) 0);
      Expect.raises ("Categorical negative prob", isInvalidDist,
        fn () => Dist.pmf (Dist.Categorical {probs = Vector.fromList [0.5, ~0.5]}) 0);
      Expect.raises ("sampleDiscreteN negative count", isInvalidInput,
        fn () => Dist.sampleDiscreteN (Dist.Bernoulli {p = 0.5}) (~1, Random.fromSeed 0w1));
      Expect.raises ("discreteQuantile p=1.1", isInvalidInput,
        fn () => Dist.discreteQuantile (Dist.Poisson {lambda = 2.0}) 1.1)
    end

  fun testContinuousTenNewFamilies () =
    let
      val pi = Math.pi
      val pi2 = pi * pi
      val eulerGamma = 0.5772156649015328606
      val ps = [0.01, 0.1, 0.25, 0.5, 0.75, 0.9, 0.99]
      val nSamp = 8000
      val seed = 0wxCAFE12349876ABCD

      val families : (string * Dist.t * real option * real option) list = [
        ("Cauchy(1.5, 2.0)", Dist.Cauchy {loc = 1.5, scale = 2.0}, NONE, NONE),
        ("Laplace(-1.0, 1.5)", Dist.Laplace {loc = ~1.0, scale = 1.5}, SOME ~1.0, SOME 4.5),
        ("Logistic(2.0, 0.8)", Dist.Logistic {loc = 2.0, scale = 0.8},
          SOME 2.0, SOME (0.64 * pi2 / 3.0)),
        ("Pareto(2.0, 3.5)", Dist.Pareto {scale = 2.0, shape = 3.5},
          SOME (3.5 * 2.0 / 2.5),
          SOME (4.0 * 3.5 / (2.5 * 2.5 * 1.5))),
        ("HalfNormal(1.8)", Dist.HalfNormal {sigma = 1.8},
          SOME (1.8 * Math.sqrt (2.0 / pi)),
          SOME (1.8 * 1.8 * (1.0 - 2.0 / pi))),
        ("HalfCauchy(1.2)", Dist.HalfCauchy {scale = 1.2}, NONE, NONE),
        ("HalfStudentT(5.0, 1.5)", Dist.HalfStudentT {df = 5.0, scale = 1.5},
          SOME (2.0 * 1.5 * Math.sqrt (5.0 / pi) * Special.gamma 3.0 / (4.0 * Special.gamma 2.5)),
          SOME (1.5 * 1.5 * (5.0 / 3.0)
            - Math.pow (2.0 * 1.5 * Math.sqrt (5.0 / pi) * Special.gamma 3.0 / (4.0 * Special.gamma 2.5), 2.0))),
        ("InverseGamma(3.5, 2.0)", Dist.InverseGamma {shape = 3.5, scale = 2.0},
          SOME (2.0 / 2.5),
          SOME (4.0 / (2.5 * 2.5 * 1.5))),
        ("InverseGaussian(2.0, 3.0)", Dist.InverseGaussian {mu = 2.0, lambda = 3.0},
          SOME 2.0, SOME (8.0 / 3.0)),
        ("Gumbel(1.0, 2.0)", Dist.Gumbel {loc = 1.0, scale = 2.0},
          SOME (1.0 + 2.0 * eulerGamma),
          SOME (4.0 * pi2 / 6.0))
      ]
      val stdN = Dist.Normal {mu = 0.0, sigma = 1.0}
    in
      List.app (fn (name, d, expMeanOpt, expVarOpt) =>
        let
          val mOpt = Dist.mean d
          val vOpt = Dist.variance d
          val (s1, _) = Dist.sample d (Random.fromSeed seed)
          val (s2, _) = Dist.sample d (Random.fromSeed seed)
          val (sv1, _) = Dist.sampleN d (nSamp, Random.fromSeed seed)
          val (sv2, _) = Dist.sampleN d (nSamp, Random.fromSeed seed)
        in
          (case (mOpt, expMeanOpt) of
             (NONE, NONE) => check (name ^ " mean=NONE", true)
           | (SOME m, SOME em) => check (name ^ " mean", approx (1.0e~12, m, em))
           | _ => check (name ^ " mean option mismatch", false));
          (case (vOpt, expVarOpt) of
             (NONE, NONE) => check (name ^ " variance=NONE", true)
           | (SOME v, SOME ev) => check (name ^ " variance", approx (1.0e~11, v, ev))
           | _ => check (name ^ " variance option mismatch", false));
          List.app (fn p =>
            let
              val x = Dist.quantile d p
              val c = Dist.cdf d x
              val s = Dist.sf d x
              val lc = Dist.logCdf d x
              val ls = Dist.logSf d x
              val pv = Dist.pdf d x
              val lpv = Dist.logPdf d x
            in
              check (name ^ " cdf(quantile p)=p at p=" ^ Real.toString p,
                approx (1.0e~10, c, p));
              check (name ^ " cdf + sf = 1", approx (1.0e~13, c + s, 1.0));
              check (name ^ " exp(logPdf) = pdf",
                approxRel (1.0e~12, 1.0e~15, Math.exp lpv, pv));
              check (name ^ " exp(logCdf) = cdf",
                approxRel (1.0e~12, 1.0e~15, Math.exp lc, c));
              check (name ^ " exp(logSf) = sf",
                approxRel (1.0e~12, 1.0e~15, Math.exp ls, s))
            end) ps;
          check (name ^ " sample determinism", Real.== (s1, s2));
          check (name ^ " sampleN determinism & length",
            RealVector.length sv1 = nSamp andalso rvEqual (sv1, sv2));
          (case (expMeanOpt, expVarOpt) of
             (SOME em, SOME ev) =>
               let
                 val (empM, empV) = sampleMeanVarReal sv1
                 val seM = Math.sqrt (ev / Real.fromInt nSamp)
               in
                 check (name ^ " sampleN empirical mean",
                   Real.abs (empM - em) <= Real.max (0.05, 5.0 * seM));
                 check (name ^ " sampleN empirical variance",
                   approxRel (0.20, 0.1, empV, ev))
               end
           | _ => ())
        end) families;

      (* Heavy-tail & undefined-moment regimes *)
      check ("Pareto shape=1 mean/var NONE",
        not (Option.isSome (Dist.mean (Dist.Pareto {scale = 1.0, shape = 1.0})))
        andalso not (Option.isSome (Dist.variance (Dist.Pareto {scale = 1.0, shape = 1.0}))));
      check ("Pareto shape=1.5 mean finite, var NONE",
        approx (1.0e~13, Option.valOf (Dist.mean (Dist.Pareto {scale = 2.0, shape = 1.5})), 6.0)
        andalso not (Option.isSome (Dist.variance (Dist.Pareto {scale = 2.0, shape = 1.5}))));
      check ("HalfStudentT df=1 mean/var NONE, df=2 var NONE",
        not (Option.isSome (Dist.mean (Dist.HalfStudentT {df = 1.0, scale = 1.0})))
        andalso Option.isSome (Dist.mean (Dist.HalfStudentT {df = 2.0, scale = 1.0}))
        andalso not (Option.isSome (Dist.variance (Dist.HalfStudentT {df = 2.0, scale = 1.0}))));
      check ("InverseGamma shape=1 mean/var NONE, shape=2 var NONE",
        not (Option.isSome (Dist.mean (Dist.InverseGamma {shape = 1.0, scale = 1.0})))
        andalso approx (1.0e~13, Option.valOf (Dist.mean (Dist.InverseGamma {shape = 2.0, scale = 2.0})), 2.0)
        andalso not (Option.isSome (Dist.variance (Dist.InverseGamma {shape = 2.0, scale = 2.0}))));

      (* Support edge checks *)
      check ("Half-support & positive-support densities zero below support",
        Real.== (Dist.pdf (Dist.Pareto {scale = 2.0, shape = 3.0}) 1.5, 0.0)
        andalso Real.== (Dist.cdf (Dist.Pareto {scale = 2.0, shape = 3.0}) 1.5, 0.0)
        andalso Real.== (Dist.pdf (Dist.HalfNormal {sigma = 1.0}) ~0.1, 0.0)
        andalso Real.== (Dist.pdf (Dist.HalfCauchy {scale = 1.0}) ~0.1, 0.0)
        andalso Real.== (Dist.pdf (Dist.HalfStudentT {df = 3.0, scale = 1.0}) ~0.1, 0.0)
        andalso Real.== (Dist.pdf (Dist.InverseGamma {shape = 2.0, scale = 1.0}) 0.0, 0.0)
        andalso Real.== (Dist.pdf (Dist.InverseGaussian {mu = 1.0, lambda = 1.0}) 0.0, 0.0));

      (* Deep-tail logCdf / logSf non-underflow checks *)
      check ("Normal deep tail logCdf(-50) & logSf(50) finite & symmetric",
        Real.isFinite (Dist.logCdf stdN ~50.0)
        andalso Real.isFinite (Dist.logSf stdN 50.0)
        andalso approx (1.0e~12, Dist.logCdf stdN ~50.0, Dist.logSf stdN 50.0)
        andalso approx (1.0e~10, Dist.logCdf stdN ~50.0, Special.logNdtr ~50.0));
      check ("Logistic deep tail logCdf(-100) & logSf(100) finite",
        approx (1.0e~12, Dist.logCdf (Dist.Logistic {loc = 0.0, scale = 1.0}) ~100.0, ~100.0)
        andalso approx (1.0e~12, Dist.logSf (Dist.Logistic {loc = 0.0, scale = 1.0}) 100.0, ~100.0));
      check ("Gumbel deep tail logCdf(-10) finite",
        Real.isFinite (Dist.logCdf (Dist.Gumbel {loc = 0.0, scale = 1.0}) ~10.0));

      (* Invalid parameters *)
      Expect.raises ("Cauchy scale<=0", isInvalidDist,
        fn () => Dist.pdf (Dist.Cauchy {loc = 0.0, scale = 0.0}) 0.0);
      Expect.raises ("Laplace scale<=0", isInvalidDist,
        fn () => Dist.pdf (Dist.Laplace {loc = 0.0, scale = ~1.0}) 0.0);
      Expect.raises ("Logistic scale<=0", isInvalidDist,
        fn () => Dist.pdf (Dist.Logistic {loc = 0.0, scale = 0.0}) 0.0);
      Expect.raises ("Pareto shape<=0", isInvalidDist,
        fn () => Dist.pdf (Dist.Pareto {scale = 1.0, shape = 0.0}) 2.0);
      Expect.raises ("HalfNormal sigma<=0", isInvalidDist,
        fn () => Dist.pdf (Dist.HalfNormal {sigma = 0.0}) 1.0);
      Expect.raises ("HalfCauchy scale<=0", isInvalidDist,
        fn () => Dist.pdf (Dist.HalfCauchy {scale = ~0.5}) 1.0);
      Expect.raises ("HalfStudentT df<=0", isInvalidDist,
        fn () => Dist.pdf (Dist.HalfStudentT {df = 0.0, scale = 1.0}) 1.0);
      Expect.raises ("InverseGamma shape<=0", isInvalidDist,
        fn () => Dist.pdf (Dist.InverseGamma {shape = 0.0, scale = 1.0}) 1.0);
      Expect.raises ("InverseGaussian mu<=0", isInvalidDist,
        fn () => Dist.pdf (Dist.InverseGaussian {mu = 0.0, lambda = 1.0}) 1.0);
      Expect.raises ("Gumbel scale<=0", isInvalidDist,
        fn () => Dist.pdf (Dist.Gumbel {loc = 0.0, scale = 0.0}) 0.0);
      Expect.raises ("sampleN negative count", isInvalidInput,
        fn () => Dist.sampleN stdN (~1, Random.fromSeed 0w1))
    end

  fun testEdgeAndExtremeRegressions () =
    let
      val isLimit = isStatsErr StatsError.LimitExceeded
      val seed = 0wxA1B2C3D4E5F60708
      val hn2 = Dist.HalfNormal {sigma = 2.0}
      val hstBig = Dist.HalfStudentT {df = 1.0e14, scale = 2.0}
      val gum01 = Dist.Gumbel {loc = 0.0, scale = 1.0}
      val igStiff = Dist.InverseGaussian {mu = 1.0, lambda = 1.0e10}

      val (betaTiny, _) = Dist.sampleN (Dist.BetaDist {alpha = 0.01, beta = 0.01}) (200, Random.fromSeed seed)
      val (fTiny, _) = Dist.sampleN (Dist.FisherF {df1 = 0.02, df2 = 0.02}) (200, Random.fromSeed 0wxA1B2C3D4E5F60709)
      val (igTiny, _) = Dist.sampleN (Dist.InverseGamma {shape = 0.01, scale = 1.0}) (200, Random.fromSeed 0wxA1B2C3D4E5F6070A)

      fun allFiniteIn (v : RealVector.vector, pred : real -> bool) : bool =
        let
          val n = RealVector.length v
          fun loop i =
            if i >= n then true
            else
              let val x = RealVector.sub (v, i)
              in Real.isFinite x andalso pred x andalso loop (i + 1) end
        in
          loop 0
        end

      val (binTiny, _) = Dist.sampleDiscreteN (Dist.Binomial {n = 100, p = 1.0e~20}) (200, Random.fromSeed seed)
      val (pois30, _) = Dist.sampleDiscreteN (Dist.Poisson {lambda = 30.0}) (16000, Random.fromSeed seed)
      val (p30Mean, p30Var) = sampleMeanVarInt pois30
      val p30Se = Math.sqrt (30.0 / 16000.0)

      val catLead = Dist.Categorical {probs = Vector.fromList [0.0, 0.0, 1.0, 0.0]}
      val catTrail = Dist.Categorical {probs = Vector.fromList [1.0, 1.0, 1.0, 0.0]}
      val (cLeadS, _) = Dist.sampleDiscreteN catLead (200, Random.fromSeed seed)
      val (cTrailS, _) = Dist.sampleDiscreteN catTrail (1000, Random.fromSeed seed)
    in
      (* Extra continuous family extreme tails, moments, tiny-shape sampling *)
      check ("HalfNormal(2) quantile(1-1e-15) accurate (no +inf)",
        approxRel (1.0e~10, 0.0, Dist.quantile hn2 (1.0 - 1.0e~15), 16.053914036067784));
      check ("HalfStudentT(1e14, 2) mean & variance accurate (no cancellation)",
        approxRel (1.0e~10, 0.0, Option.valOf (Dist.mean hstBig), 1.5957691216057427)
        andalso approxRel (1.0e~10, 0.0, Option.valOf (Dist.variance hstBig), 1.4535209105297164));
      check ("Gumbel(0, 1) logSf(1000) = -1000 (not -inf)",
        approx (1.0e~12, Dist.logSf gum01 1000.0, ~1000.0));
      check ("InverseGaussian(1, 1e10) cdf(1.0) matches mpmath",
        approxRel (1.0e~10, 0.0, Dist.cdf igStiff 1.0, 0.50000199471140196));
      check ("InverseGaussian(1, 1e10) logCdf(0.999) matches mpmath",
        approxRel (1.0e~10, 0.0, Dist.logCdf igStiff 0.999, ~5010.5292136744451));
      check ("InverseGaussian(1, 1e10) median & q(1e-15) match mpmath",
        approxRel (1.0e~10, 0.0, Dist.quantile igStiff 0.5, 0.99999999995)
        andalso approxRel (1.0e~9, 0.0, Dist.quantile igStiff 1.0e~15, 0.99992058964992893));
      check ("Beta(0.01, 0.01) sampleN finite in [0, 1] (no 0/0 NaN)",
        allFiniteIn (betaTiny, fn x => x >= 0.0 andalso x <= 1.0));
      check ("FisherF(0.02, 0.02) sampleN non-NaN >= 0",
        let
          val n = RealVector.length fTiny
          fun ok i =
            if i >= n then true
            else
              let val x = RealVector.sub (fTiny, i)
              in not (Real.isNan x) andalso x >= 0.0 andalso ok (i + 1) end
        in ok 0 end);
      check ("InverseGamma(0.01, 1) sampleN non-NaN >= 0",
        let
          val n = RealVector.length igTiny
          fun ok i =
            if i >= n then true
            else
              let val x = RealVector.sub (igTiny, i)
              in not (Real.isNan x) andalso x >= 0.0 andalso ok (i + 1) end
        in ok 0 end);

      (* Discrete large-parameter Stirling logPmf accuracy vs 50-digit mpmath *)
      check ("Binomial(1e8, 0.3) logPmf(3e7) matches mpmath",
        approxRel (1.0e~12, 0.0, Dist.logPmf (Dist.Binomial {n = 100000000, p = 0.3}) 30000000, ~9.3489550341834419));
      check ("Poisson(1e8) logPmf(1e8) matches mpmath",
        approxRel (1.0e~12, 0.0, Dist.logPmf (Dist.Poisson {lambda = 1.0e8}) 100000000, ~10.129278906014189));
      check ("NegativeBinomial(1e8, 0.5) logPmf(1e8) matches mpmath",
        approxRel (1.0e~12, 0.0, Dist.logPmf (Dist.NegativeBinomial {r = 1.0e8, p = 0.5}) 100000000, ~10.475852496710828));

      (* Discrete sampling & quantile edge fixes *)
      check ("Binomial(100, 1e-20) sampleDiscreteN no Overflow & all 0",
        Vector.foldl (fn (k, ok) => ok andalso k = 0) true binTiny);
      check ("Poisson(30) PTRS empirical mean & variance accurate",
        Real.abs (p30Mean - 30.0) <= 5.0 * p30Se
        andalso approxRel (0.10, 0.0, p30Var, 30.0));
      check ("Categorical [0, 0, 1, 0] never samples zero-weight categories",
        Vector.foldl (fn (k, ok) => ok andalso k = 2) true cLeadS
        andalso Dist.discreteQuantile catLead 0.5 = 2
        andalso Dist.discreteQuantile catLead 1.0 = 2);
      check ("Categorical [1, 1, 1, 0] never samples trailing zero-weight category",
        Vector.foldl (fn (k, ok) => ok andalso k >= 0 andalso k <= 2) true cTrailS
        andalso Dist.discreteQuantile catTrail 1.0 = 2);
      Expect.raises ("Geometric(1e-20) discreteQuantile raises LimitExceeded", isLimit,
        fn () => ignore (Dist.discreteQuantile (Dist.Geometric {p = 1.0e~20}) 0.5));
      Expect.raises ("Poisson(1e25) sampleDiscrete raises LimitExceeded", isLimit,
        fn () => ignore (Dist.sampleDiscrete (Dist.Poisson {lambda = 1.0e25}) (Random.fromSeed seed)));
      Expect.raises ("Poisson(1e25) discreteQuantile raises LimitExceeded", isLimit,
        fn () => ignore (Dist.discreteQuantile (Dist.Poisson {lambda = 1.0e25}) 0.5))
    end

  val tests =
    Test.describe "stats/core/discrete_extra"
      [Test.it "discrete-all-eight-families" testDiscreteAllEightFamilies,
       Test.it "continuous-ten-new-families" testContinuousTenNewFamilies,
       Test.it "edge-and-extreme-regressions" testEdgeAndExtremeRegressions]
end

structure StatsCoreDiscreteExtraTestsMain =
  Main (struct val name = "stats/core/discrete_extra" val tests = StatsCoreDiscreteExtraTests.tests end)
val () = StatsCoreDiscreteExtraTestsMain.main ()

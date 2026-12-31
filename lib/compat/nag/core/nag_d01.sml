(* NAG Mark 31.1 Chapter D01 1D and multidimensional quadrature facade.

   Implements: NAG_D01 *)
structure NagD01 :> NAG_D01 =
struct
  structure RealMap = OrdMapFn (struct
    type ord_key = real
    val compare = Real.compare
  end)

  type bound = Integrate.bound
  type osc_weight = Integrate.osc_weight
  type sparse_rule = Integrate.sparse_rule
  type quad_opts = Integrate.quad_opts
  type quad_result = Integrate.quad_result
  type cubature_opts = Integrate.cubature_opts
  type mc_result = Integrate.mc_result
  type qmc_sequence = Qmc.sequence

  datatype gauss_rule =
      GaussLegendre
    | GaussHermite
    | GaussLaguerre of real
    | GaussJacobi of real * real
    | GaussChebyshev1
    | GaussChebyshev2
    | GaussLobatto
    | GaussRadau
    | ClenshawCurtis

  val defaultQuadOpts = Integrate.defaultQuadOpts
  val defaultCubatureOpts = Integrate.defaultCubatureOpts

  datatype quad_rcomm_core = QuadRcommCore of {
    opts : quad_opts,
    a : bound,
    b : bound,
    pendingX : real,
    cache : real RealMap.map
  }

  type d01ra_state = quad_rcomm_core
  type d01rk_state = quad_rcomm_core

  datatype d01ra_input =
      D01raStart of {
        opts : quad_opts,
        a : bound,
        b : bound
      }
    | D01raEval of {
        state : d01ra_state,
        values : RealVector.vector
      }

  datatype d01ra_step =
      D01raNeedEval of {
        points : RealVector.vector,
        state : d01ra_state
      }
    | D01raDone of quad_result

  datatype d01rk_input =
      D01rkStart of {
        opts : quad_opts,
        a : bound,
        b : bound
      }
    | D01rkEval of {
        state : d01rk_state,
        fx : real
      }

  datatype d01rk_step =
      D01rkNeedEval of {
        x : real,
        state : d01rk_state
      }
    | D01rkDone of quad_result

  datatype core_step =
      CoreNeed of real * quad_rcomm_core
    | CoreDone of quad_result

  fun driveQuad (opts : quad_opts, a : bound, b : bound,
                 cache : real RealMap.map) : core_step =
    let
      exception NeedEval of real
      fun probe (x : real) : real =
        case RealMap.find (cache, x) of
          SOME y => y
        | NONE => raise NeedEval x
    in
      CoreDone (Integrate.quad opts (probe, a, b))
      handle NeedEval x =>
        CoreNeed (x, QuadRcommCore {
          opts = opts,
          a = a,
          b = b,
          pendingX = x,
          cache = cache
        })
    end

  fun toD01raStep (CoreDone r) = D01raDone r
    | toD01raStep (CoreNeed (x, st)) =
        D01raNeedEval {points = RealVector.fromList [x], state = st}

  fun toD01rkStep (CoreDone r) = D01rkDone r
    | toD01rkStep (CoreNeed (x, st)) =
        D01rkNeedEval {x = x, state = st}

  fun d01raInit (opts : quad_opts) (a : bound, b : bound) : d01ra_step =
    toD01raStep (driveQuad (opts, a, b, RealMap.empty))

  fun d01raStep (QuadRcommCore st, values : RealVector.vector) : d01ra_step =
    if RealVector.length values <> 1 then
      MathError.raiseError (MathError.DimensionMismatch, "NagD01.d01ra",
        "values vector length must match requested points length")
    else
      let
        val fx = RealVector.sub (values, 0)
        val cache' = RealMap.insert (#cache st, #pendingX st, fx)
      in
        toD01raStep (driveQuad (#opts st, #a st, #b st, cache'))
      end

  fun d01ra (D01raStart {opts, a, b}) = d01raInit opts (a, b)
    | d01ra (D01raEval {state, values}) = d01raStep (state, values)

  fun d01rkInit (opts : quad_opts) (a : bound, b : bound) : d01rk_step =
    toD01rkStep (driveQuad (opts, a, b, RealMap.empty))

  fun d01rkStep (QuadRcommCore st, fx : real) : d01rk_step =
    let
      val cache' = RealMap.insert (#cache st, #pendingX st, fx)
    in
      toD01rkStep (driveQuad (#opts st, #a st, #b st, cache'))
    end

  fun d01rk (D01rkStart {opts, a, b}) = d01rkInit opts (a, b)
    | d01rk (D01rkEval {state, fx}) = d01rkStep (state, fx)

  fun d01aj opts (f, a, b) =
    Integrate.quad opts (f, Integrate.Finite a, Integrate.Finite b)

  fun d01ak opts (f, a, b) =
    Integrate.quad opts (f, Integrate.Finite a, Integrate.Finite b)

  val d01al = Integrate.quadPoints
  val d01am = Integrate.quad
  val d01an = Integrate.quadOsc
  val d01ap = Integrate.quadAlgLog
  val d01aq = Integrate.quadCauchy
  val d01da = Integrate.dblQuad
  val d01es = Integrate.sparseGrid
  val d01fc = Integrate.cubature
  val d01ga = Integrate.gillMiller
  val d01gb = Integrate.quadMc
  val d01rj = Integrate.quad

  fun d01tb (GaussLegendre, n) = Integrate.gaussLegendre n
    | d01tb (GaussHermite, n) = Integrate.gaussHermite n
    | d01tb (GaussLaguerre alpha, n) = Integrate.gaussLaguerre (n, alpha)
    | d01tb (GaussJacobi (alpha, beta), n) = Integrate.gaussJacobi (n, alpha, beta)
    | d01tb (GaussChebyshev1, n) = Integrate.gaussChebyshev1 n
    | d01tb (GaussChebyshev2, n) = Integrate.gaussChebyshev2 n
    | d01tb (GaussLobatto, n) = Integrate.gaussLobatto n
    | d01tb (GaussRadau, n) = Integrate.gaussRadau n
    | d01tb (ClenshawCurtis, n) = Integrate.clenshawCurtis n

  val d01xb = Integrate.quadQmc

  val nag_quad_1d_fin_gen = d01aj
  val nag_quad_1d_osc_gen = d01ak
  val nag_quad_1d_fin_breakpts = d01al
  val nag_quad_1d_inf = d01am
  val nag_quad_1d_fin_wt_trig = d01an
  val nag_quad_1d_inf_wt_trig = Integrate.quadFourier
  val nag_quad_1d_fin_wt_alglog = d01ap
  val nag_quad_1d_fin_wt_cauchy = d01aq
  val nag_quad_1d_tanh_sinh = Integrate.tanhSinh
  val nag_quad_1d_gen = d01rj
  val nag_quad_1d_gen_vec_multi_rcomm = d01ra
  val nag_quad_1d_gen_rcomm = d01rk
  val nag_quad_gauss_weights = d01tb
  val nag_quad_1d_data = d01ga
  val nag_quad_1d_trapz = Integrate.trapz
  val nag_quad_1d_simpson = Integrate.simpson
  val nag_quad_2d_fin = d01da
  val nag_quad_3d_fin = Integrate.tplQuad
  val nag_quad_md_sgq_multi_vec = d01es
  val nag_quad_md_adapt = d01fc
  val nag_quad_md_mc = d01gb
  val nag_quad_md_qmc = d01xb
end

(* NAG Mark 31.1 Chapter C05 transcendental roots and nonlinear systems facade.

   Implements: NAG_C05 *)
structure NagC05 :> NAG_C05 =
struct
  structure RealMap = OrdMapFn (struct
    type ord_key = real
    val compare = Real.compare
  end)

  type root_result = RootFind.root_result
  type bracket_result = RootFind.bracket_result
  type sys_result = RootFind.sys_result
  type broyden_kind = RootFind.broyden_kind
  type anderson_kind = RootFind.anderson_kind

  datatype lambert_branch =
      PrincipalBranch
    | LowerBranch

  datatype c05az_state = C05azState of {
    a : real,
    b : real,
    tol : real,
    maxIter : int,
    pendingX : real,
    cache : real RealMap.map
  }

  datatype c05az_input =
      C05azStart of {
        a : real,
        b : real,
        tol : real,
        maxIter : int
      }
    | C05azEval of {
        state : c05az_state,
        fx : real
      }

  datatype c05az_step =
      C05azNeedEval of {
        x : real,
        state : c05az_state
      }
    | C05azDone of root_result

  val c05ay = RootFind.brent

  fun driveC05az (a : real, b : real, tol : real, maxIter : int,
                  cache : real RealMap.map) : c05az_step =
    let
      exception NeedEval of real
      fun probe (x : real) : real =
        case RealMap.find (cache, x) of
          SOME y => y
        | NONE => raise NeedEval x
    in
      C05azDone (RootFind.brent {
        f = probe,
        a = a,
        b = b,
        tol = tol,
        maxIter = maxIter
      })
      handle NeedEval x =>
        C05azNeedEval {
          x = x,
          state = C05azState {
            a = a,
            b = b,
            tol = tol,
            maxIter = maxIter,
            pendingX = x,
            cache = cache
          }
        }
    end

  fun c05azInit {a, b, tol, maxIter} : c05az_step =
    driveC05az (a, b, tol, maxIter, RealMap.empty)

  fun c05azStep (C05azState st, fx : real) : c05az_step =
    let
      val cache' = RealMap.insert (#cache st, #pendingX st, fx)
    in
      driveC05az (#a st, #b st, #tol st, #maxIter st, cache')
    end

  fun c05az (C05azStart spec) = c05azInit spec
    | c05az (C05azEval {state, fx}) = c05azStep (state, fx)

  fun c05ba (PrincipalBranch, x) = Special.lambertW0 x
    | c05ba (LowerBranch, x) = Special.lambertWm1 x

  val c05bb = Special.lambertWComplex

  fun c05qb {f, x0, tol} =
    let
      val n = RealVector.length x0
      val budget = Int.max (200, 200 * (n + 1))
    in
      RootFind.powellHybrid {
        f = f,
        jac = NONE,
        x0 = x0,
        tol = tol,
        maxEval = budget
      }
    end

  fun c05qc {f, x0, tol, maxEval} =
    RootFind.powellHybrid {
      f = f,
      jac = NONE,
      x0 = x0,
      tol = tol,
      maxEval = maxEval
    }

  fun c05rb {f, jac, x0, tol} =
    let
      val n = RealVector.length x0
      val budget = Int.max (100, 100 * (n + 1))
    in
      RootFind.powellHybrid {
        f = f,
        jac = SOME jac,
        x0 = x0,
        tol = tol,
        maxEval = budget
      }
    end

  fun c05rc {f, jac, x0, tol, maxEval} =
    RootFind.powellHybrid {
      f = f,
      jac = SOME jac,
      x0 = x0,
      tol = tol,
      maxEval = maxEval
    }

  val nag_zero_cont_func_bd_1 = c05ay
  val nag_zero_cont_func_bd_rcomm = c05az
  val nag_lambert_w = c05ba
  val nag_lambert_w0 = Special.lambertW0
  val nag_lambert_wm1 = Special.lambertWm1
  val nag_lambert_w_complex = c05bb
  val nag_zero_nonlin_eqns_hybrd_easy = c05qb
  val nag_zero_nonlin_eqns_hybrd = c05qc
  val nag_zero_nonlin_eqns_hybrj_easy = c05rb
  val nag_zero_nonlin_eqns_hybrj = c05rc
  val nag_zero_bracket = RootFind.bracket
  val nag_zero_cont_func_toms748 = RootFind.toms748
  val nag_zero_cont_func_newton = RootFind.newton1d
  val nag_zero_cont_func_halley = RootFind.halley1d
  val nag_zero_nonlin_eqns_newton = RootFind.dampedNewton
  val nag_zero_nonlin_eqns_broyden = RootFind.broyden
  val nag_fixed_point_anderson = RootFind.anderson
end

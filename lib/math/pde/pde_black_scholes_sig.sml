(* 1D Black-Scholes financial PDE solvers: Crank-Nicolson with Rannacher
   half-step startup, BDF2, and Projected SOR (PSOR) early-exercise for
   European, American, and single/double barrier options, plus closed-form
   analytic pricing (`d03nd`) and Vecer 1D PDE arithmetic average-price Asian
   options (`d03ne`).

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `D03` (`d03nc`, `d03nd`, `d03ne`);
   `OptionPricing`. *)
signature PDE_BLACK_SCHOLES =
sig
  (* ---- Option, barrier, and scheme types ---- *)

  (* Vanilla option payoff type. *)
  datatype option_kind =
      Call (* Right to buy underlying at strike `K`: payoff `max(S - K, 0)`. *)
    | Put  (* Right to sell underlying at strike `K`: payoff `max(K - S, 0)`. *)

  (* Exercise timing style. *)
  datatype exercise_style =
      European (* Exercise permitted only at maturity `T`. *)
    | American (* Early exercise permitted continuously for `0 <= t <= T` (solved via PSOR). *)

  (* Continuous knock-out barrier configuration for the Black-Scholes PDE domain. *)
  datatype barrier_spec =
      NoBarrier                                                      (* Standard unbounded spot domain `[0, sMax]`. *)
    | DownAndOut of {barrier : real, rebate : real}                  (* Knocks out if spot hits `barrier < spot`, paying `rebate`. *)
    | UpAndOut of {barrier : real, rebate : real}                    (* Knocks out if spot hits `barrier > spot`, paying `rebate`. *)
    | DoubleKnockOut of {
        lower : real,
        upper : real,
        lowerRebate : real,
        upperRebate : real
      }                                                              (* Knocks out if spot hits `lower` or `upper`, paying the corresponding rebate. *)

  (* Strike convention for continuously monitored arithmetic average-price Asian options (`d03ne`). *)
  datatype asian_strike =
      FixedStrike    (* Payoff `max(A_T - K, 0)` (Call) or `max(K - A_T, 0)` (Put). *)
    | FloatingStrike (* Payoff `max(S_T - A_T, 0)` (Call) or `max(A_T - S_T, 0)` (Put). *)

  (* Implicit time-stepping scheme for the 1D Black-Scholes PDE. *)
  datatype time_scheme =
      CrankNicolsonRannacher (* Four implicit Euler half-steps at expiry followed by Crank-Nicolson. *)
    | Bdf2                   (* Two implicit Euler half-steps at expiry followed by L-stable BDF2. *)

  (* Standard Black-Scholes market parameters. *)
  type market_params = {
    spot : real,
    strike : real,
    maturity : real,
    rate : real,
    dividend : real,
    volatility : real
  }

  (* Option value and finite-difference or closed-form Greeks at `spot`. *)
  type greeks = {
    price : real,
    delta : real,
    gamma : real,
    vega : real,
    theta : real,
    rho : real
  }

  (* Grid, time-stepping, and PSOR configuration for 1D Black-Scholes PDE solves. *)
  type pde_options = {
    scheme : time_scheme,
    numSpot : int,
    numTime : int,
    sMaxFactor : real,
    psorOmega : real,
    psorTol : real,
    psorMaxIter : int,
    limits : PdeLimits.t option
  }

  (* Immutable 1D Black-Scholes PDE solution over the spatial spot grid and interpolated at `spot`. *)
  type pde_result = {
    scheme : time_scheme,
    spotGrid : RealVector.vector,
    values : RealVector.vector,
    deltaGrid : RealVector.vector,
    gammaGrid : RealVector.vector,
    price : real,
    delta : real,
    gamma : real,
    theta : real,
    steps : int,
    gridSize : int
  }

  (* Result of a continuously monitored arithmetic average-price Asian option PDE solve (`d03ne`). *)
  type asian_result = {
    price : real,
    delta : real,
    gamma : real,
    geometricLowerBound : real,
    steps : int,
    gridSize : int
  }

  (* Default 1D Black-Scholes PDE options (`CrankNicolsonRannacher`, `numSpot = 200`, `numTime = 200`, `sMaxFactor = 4.0`). *)
  val defaultPdeOptions : pde_options

  (* ---- Solvers ---- *)

  (* `solvePde opts spec` prices European, American, or single/double barrier options via 1D Black-Scholes PDE.

     Uses a kink-aligned spot grid, Rannacher damping or BDF2 time stepping, and Projected
     SOR for American early-exercise complementarity (`d03nc`).

     Raises: `PdeError.Error` on invalid market parameters, barriers, options, convergence failure, or limits.

     Equivalents: NAG Mark 31.1 `d03nc`. *)
  val solvePde : pde_options -> {
    kind : option_kind,
    style : exercise_style,
    barrier : barrier_spec,
    params : market_params
  } -> pde_result

  (* `solveGeneralPde opts spec` solves the 1D Black-Scholes PDE with local volatility and term-structure callbacks.

     Integrates `V_tau = 0.5 * sigma(S,t)^2 * S^2 * V_SS + (r(t) - q(t)) * S * V_S - r(t) * V`
     with custom terminal `payoff` and optional American early exercise (`d03nc`).

     Raises: `PdeError.Error` on invalid grid, callbacks, convergence failure, non-finite values, or limits.

     Equivalents: NAG Mark 31.1 `d03nc`. *)
  val solveGeneralPde : pde_options -> {
    spot : real,
    sMin : real,
    sMax : real,
    maturity : real,
    rate : real -> real,
    dividend : real -> real,
    volatility : real * real -> real,
    payoff : real -> real,
    lowerBc : real -> real,
    upperBc : real -> real,
    american : bool
  } -> pde_result

  (* `analytic spec` evaluates closed-form Black-Scholes price and Greeks for European vanilla or single-barrier options.

     Uses Special.erfc for full double-precision normal CDF accuracy and Reiner-Rubinstein
     formulas for `DownAndOut` and `UpAndOut` barriers (`d03nd`).

     Raises: `PdeError.Error` on invalid market parameters, double barriers, or non-finite inputs.

     Equivalents: NAG Mark 31.1 `d03nd`; `OptionPricing`. *)
  val analytic : {
    kind : option_kind,
    barrier : barrier_spec,
    params : market_params
  } -> greeks

  (* `solveAveragePrice opts spec` prices continuously monitored arithmetic Asian options via Vecer's 1D PDE (`d03ne`).

     Solves the exact numeraire-reduced 1D parabolic PDE with Rannacher Crank-Nicolson
     stepping and also computes the closed-form Kemna-Vorst geometric Asian price.

     Raises: `PdeError.Error` on invalid market parameters, options, non-finite inputs, or limits.

     Equivalents: NAG Mark 31.1 `d03ne`. *)
  val solveAveragePrice : pde_options -> {
    kind : option_kind,
    strikeType : asian_strike,
    params : market_params
  } -> asian_result
end

(* Private shared numerical and collection helpers for lib/finance (not exported). *)

structure FinanceUtil =
struct
  structure CurrencyMap = OrdMapFn (
    struct
      type ord_key = Money.currency
      val compare = Money.compareCurrency
    end)

  structure CurrencySet = OrdSetFn (
    struct
      type ord_key = Money.currency
      val compare = Money.compareCurrency
    end)

  structure MarketIdMap = OrdMapFn (
    struct
      type ord_key = Money.market_id
      val compare = Money.compareMarketId
    end)

  (* Exact ISDA exponential sub-interval integrals:
     phi1(k, dt) = integral_0^dt exp(-k * x) dx
     phi2(k, dt) = integral_0^dt x * exp(-k * x) dx *)
  fun phi1 (k : real, dt : real) : real =
    let
      val x = k * dt
    in
      if Real.abs x < 1.0e~2 then
        dt * (1.0 - x * (0.5 - x * (1.0 / 6.0 - x * (1.0 / 24.0
              - x * (1.0 / 120.0 - x * (1.0 / 720.0 - x / 5040.0))))))
      else
        (1.0 - Math.exp (~x)) / k
    end

  fun phi2 (k : real, dt : real) : real =
    let
      val x = k * dt
    in
      if Real.abs x < 5.0e~2 then
        dt * dt * (0.5 - x * (1.0 / 3.0 - x * (1.0 / 8.0 - x * (1.0 / 30.0
                   - x * (1.0 / 144.0 - x * (1.0 / 840.0 - x * (1.0 / 5760.0
                   - x * (1.0 / 45360.0 - x / 403200.0))))))))
      else
        (1.0 - (1.0 + x) * Math.exp (~x)) / (k * k)
    end

  (* Safeguarded Brent root-finder delegating to Optimize.brent and mapping
     failures into Money.FinanceError with caller context. *)
  fun brentSolve (
      failFn : string -> 'a,
      whereName : string,
      f : real -> real,
      a0 : real,
      fa0 : real,
      b0 : real,
      fb0 : real,
      tol : real,
      maxIter : int,
      fallbackResidualTol : real
    ) : real =
    if Real.== (fa0, 0.0) then a0
    else if Real.== (fb0, 0.0) then b0
    else if (fa0 > 0.0 andalso fb0 > 0.0) orelse (fa0 < 0.0 andalso fb0 < 0.0) then
      (ignore (failFn (whereName ^ ": root is not bracketed")); a0)
    else
      let
        fun fCached x =
          if Real.== (x, a0) then fa0
          else if Real.== (x, b0) then fb0
          else f x
        val res =
          Optimize.brent {f = fCached, a = a0, b = b0, tol = tol, maxIter = maxIter}
          handle Optimize.OptimizationError msg =>
            (ignore (failFn (whereName ^ ": " ^ msg));
             {root = a0, value = 0.0, iterations = 0, converged = false})
      in
        if #converged res orelse Real.abs (#value res) <= fallbackResidualTol then
          #root res
        else
          (ignore (failFn (whereName ^ ": Brent solver failed to converge"));
           #root res)
      end
end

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

  val stdNormal : Dist.t = Dist.Normal {mu = 0.0, sigma = 1.0}

  fun normPdf (x : real) : real = Dist.pdf stdNormal x

  fun clamp (x : real, lo : real, hi : real) : real =
    Real.max (lo, Real.min (hi, x))

  fun tryOpt (f : unit -> 'a) : 'a option =
    SOME (f ()) handle FinanceError.Error _ => NONE

  fun classifyCode (defaultCode : FinanceError.error_code, msg : string) : FinanceError.error_code =
    if String.isSubstring "exceed" msg orelse String.isSubstring "max" msg then
      FinanceError.LimitExceeded
    else if String.isSubstring "converg" msg orelse String.isSubstring "bracket" msg then
      FinanceError.ConvergenceFailure
    else if String.isSubstring "precede" msg orelse String.isSubstring "date" msg orelse String.isSubstring "window" msg then
      FinanceError.InvalidDate
    else if String.isSubstring "missing" msg orelse String.isSubstring "unknown" msg
            orelse String.isSubstring "not found" msg orelse String.isSubstring "absent" msg
            orelse String.isSubstring "no FX" msg orelse String.isSubstring "no discount" msg
            orelse String.isSubstring "no default" msg then
      FinanceError.MissingMarketData
    else if String.isSubstring "unsupported" msg orelse String.isSubstring "incompatible" msg then
      FinanceError.UnsupportedOperation
    else if String.isSubstring "currency" msg then
      FinanceError.InvalidCurrency
    else if String.isSubstring "non-finite" msg then
      FinanceError.InvalidAmount
    else
      defaultCode

  fun listLastOpt [] = NONE
    | listLastOpt [x] = SOME x
    | listLastOpt (_ :: rest) = listLastOpt rest

  fun act365Frac (asOf : CivilDate.t, d : CivilDate.t) : real =
    Real.fromInt (CivilDate.diffDays (asOf, d)) / 365.0

  fun checkFinite mkExn (whereName : string, label : string, x : real) : real =
    if Real.isFinite x then x
    else raise (mkExn (whereName, label ^ " must be finite"))

  fun checkPosFinite mkExn (whereName : string, label : string, x : real) : real =
    if Real.isFinite x andalso x > 0.0 then x
    else raise (mkExn (whereName, label ^ " must be finite and strictly positive"))

  fun checkNonNegFinite mkExn (whereName : string, label : string, x : real) : real =
    if Real.isFinite x andalso x >= 0.0 then x
    else raise (mkExn (whereName, label ^ " must be finite and non-negative"))

  fun checkNonEmpty mkExn (whereName : string, label : string, s : string) : string =
    if String.size s > 0 then s
    else raise (mkExn (whereName, label ^ " must be non-empty"))

  fun safeYearFrac mkExn (whereName : string, dc : BusinessCalendar.day_count, d1 : CivilDate.t, d2 : CivilDate.t) : real =
    let
      val tau =
        BusinessCalendar.yearFraction dc (d1, d2)
        handle CivilDate.CalendarError msg => raise (mkExn (whereName, "day-count error: " ^ msg))
    in
      checkFinite mkExn (whereName, "yearFraction", tau)
    end

  fun safeGenerateSchedule mkExn (whereName : string, spec : BusinessCalendar.schedule_spec) : CivilDate.t list =
    BusinessCalendar.generateSchedule spec
    handle CivilDate.CalendarError msg => raise (mkExn (whereName, "invalid schedule: " ^ msg))

  fun schedulePeriods mkExn (whereName : string, spec : BusinessCalendar.schedule_spec) : (CivilDate.t * CivilDate.t) list =
    let
      val dates = safeGenerateSchedule mkExn (whereName, spec)
      fun pairUp (ds, acc) =
        case ds of
          [] => List.rev acc
        | [_] => List.rev acc
        | d1 :: (rest as d2 :: _) =>
            (case CivilDate.compare (d1, d2) of
               LESS => pairUp (rest, (d1, d2) :: acc)
             | _ => raise (mkExn (whereName, "schedule produced non-increasing dates")))
      val periods = pairUp (dates, [])
    in
      case periods of
        [] => raise (mkExn (whereName, "schedule produced fewer than 2 dates"))
      | _ => periods
    end

  fun lookupNotional (defaultN : real, schedOpt : (CivilDate.t * real) list option, d : CivilDate.t) : real =
    case schedOpt of
      NONE => defaultN
    | SOME rows =>
        let
          fun go ([], cur) = cur
            | go ((dt, nv) :: rest, cur) =
                if CivilDate.compare (dt, d) <> GREATER then go (rest, nv)
                else cur
        in
          go (rows, defaultN)
        end

  fun partitionPastFuture (asOf : CivilDate.t, dates : CivilDate.t vector) : CivilDate.t list * CivilDate.t list =
    let
      val len = Vector.length dates
      fun go (i, pastRev, futRev) =
        if i >= len then (List.rev pastRev, List.rev futRev)
        else
          let
            val d = Vector.sub (dates, i)
          in
            case CivilDate.compare (d, asOf) of
              LESS => go (i + 1, d :: pastRev, futRev)
            | _ => go (i + 1, pastRev, d :: futRev)
          end
    in
      go (0, [], [])
    end

  fun mergeSortedTimes (a : real list, b : real list) : real list =
    case (a, b) of
      ([], ys) => ys
    | (xs, []) => xs
    | (x :: xt, y :: yt) =>
        if Real.abs (x - y) <= 1.0e~12 then x :: mergeSortedTimes (xt, yt)
        else if x < y then x :: mergeSortedTimes (xt, y :: yt)
        else y :: mergeSortedTimes (x :: xt, yt)

  fun filterOpenInterval (lo : real, hi : real, xs : real vector, len : int) : real list =
    let
      fun go (i, acc) =
        if i >= len then List.rev acc
        else
          let
            val x = Vector.sub (xs, i)
          in
            if x >= hi - 1.0e~12 then List.rev acc
            else if x > lo + 1.0e~12 then go (i + 1, x :: acc)
            else go (i + 1, acc)
          end
    in
      go (0, [])
    end

  fun sha256Parts (parts : string list) : string =
    let
      val ctx = List.foldl (fn (s, c) => Sha256.updateString (c, s)) Sha256.empty parts
    in
      Sha256.finishHex ctx
    end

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

  (* Hull-White 1F (G1++ / Brigo-Mercurio) exact formulas. *)
  fun hw1fB (a : real, u : real) : real =
    if u <= 0.0 then 0.0
    else
      let
        val z = a * u
      in
        if Real.abs z < 1.0e~3 then
          u * (1.0 - z * (0.5 - z * (1.0 / 6.0 - z * (1.0 / 24.0 - z * (1.0 / 120.0 - z / 720.0)))))
        else
          ~(Special.expm1 (~z)) / a
      end

  fun hw1fC (a : real, u : real) : real =
    if u <= 0.0 then 0.0
    else
      let
        val z = a * u
      in
        if Real.abs z < 1.0e~3 then
          u * u * (0.5 - z * (1.0 / 6.0 - z * (1.0 / 24.0 - z * (1.0 / 120.0 - z / 720.0))))
        else
          (u - hw1fB (a, u)) / a
      end

  fun hw1fVr ({meanReversion = a, sigma} : {meanReversion : real, sigma : real}, u : real) : real =
    if u <= 0.0 orelse Real.== (sigma, 0.0) then 0.0
    else
      let
        val z = a * u
        val s2 = sigma * sigma
      in
        if Real.abs z < 1.0e~3 then
          s2 * u * u * u * (1.0 / 3.0 - z * (0.25 - z * (7.0 / 60.0 - z * (1.0 / 24.0 - z * (31.0 / 2520.0)))))
        else
          let
            val b = ~(Special.expm1 (~z)) / a
            val term2 = ~(Special.expm1 (~2.0 * z)) / (2.0 * a)
          in
            Real.max (0.0, (s2 / (a * a)) * (u - 2.0 * b + term2))
          end
      end

  fun hw1fVarX ({meanReversion = a, sigma} : {meanReversion : real, sigma : real}, dt : real) : real =
    if dt <= 0.0 orelse Real.== (sigma, 0.0) then 0.0
    else
      let
        val z = a * dt
        val s2 = sigma * sigma
      in
        if 2.0 * Real.abs z < 1.0e~3 then
          s2 * dt * (1.0 - z * (1.0 - z * (2.0 / 3.0 - z * (1.0 / 3.0 - z * (2.0 / 15.0)))))
        else
          Real.max (0.0, (s2 / (2.0 * a)) * (~(Special.expm1 (~2.0 * z))))
      end

  fun fxVolCandidates (bCode : string, qCode : string) : (string * bool) list = [
    (bCode ^ qCode ^ "-VOL", false),
    (qCode ^ bCode ^ "-VOL", true),
    (bCode ^ "/" ^ qCode ^ "-VOL", false),
    (qCode ^ "/" ^ bCode ^ "-VOL", true),
    (bCode ^ qCode, false),
    (qCode ^ bCode, true),
    (bCode ^ "/" ^ qCode, false),
    (qCode ^ "/" ^ bCode, true),
    ("FX-" ^ bCode ^ qCode, false),
    ("FX-" ^ qCode ^ bCode, true),
    ("FX:" ^ bCode ^ "/" ^ qCode, false),
    ("FX:" ^ qCode ^ "/" ^ bCode, true)
  ]

  fun resolveDiscountCurveOpt {findDefault, findById, currencyOf, depCurveIds, ccy} =
    case tryOpt findDefault of
      SOME yc => SOME yc
    | NONE =>
        let
          fun find [] = NONE
            | find (cid :: rest) =
                (case tryOpt (fn () => findById cid) of
                   SOME yc => if currencyOf yc = ccy then SOME yc else find rest
                 | NONE => find rest)
        in
          find depCurveIds
        end

  (* Safeguarded Brent root-finder delegating to Optimize.brent and mapping
     failures into FinanceError.Error with caller context. *)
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
    if not (Real.isFinite fa0) orelse not (Real.isFinite fb0) then
      (ignore (failFn (whereName ^ ": non-finite bracket endpoint evaluation")); a0)
    else if Real.== (fa0, 0.0) then a0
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
          handle MathError.Error {msg, ...} =>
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

(* Explicit resource ceilings for Monte Carlo simulation, PDE grids, and XVA
   exposure engines in `lib/finance`, replacing hardcoded module-internal caps.

   Area: Mathematics, time, and finance

   Equivalents: QuantLib `MonteCarlo` / `FdmMesher` step limits; OpenGamma Strata
   simulation grid bounds. *)
signature FINANCE_LIMITS =
sig
  (* Resource ceilings preventing runaway Monte Carlo, PDE, or bootstrap allocations. *)
  type t = {
    maxScenarioCells : IntInf.int,
    maxPaths : int,
    maxGridDates : int,
    maxPdeSpaceNodes : int,
    maxPdeTimeSteps : int,
    maxLsmDegree : int,
    maxBootstrapIters : int,
    maxCurvePillars : int
  }

  (* Default workstation resource limits. *)
  val default : t

  (* Tight resource limits proven safe inside a 16 MiB fixed-heap VM. *)
  val strict : t

  (* Generous resource limits for large institutional risk runs. *)
  val unlimited : t

  (* `validate lim` verifies that every numeric cap in `lim` is strictly positive.

     Raises: `FinanceError.Error` with `LimitExceeded` if any cap is `<= 0`.

     Example: `(validate default; true)` *)
  val validate : t -> unit
end

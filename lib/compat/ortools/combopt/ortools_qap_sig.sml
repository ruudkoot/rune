(* Shallow vendor-isolated Google OR-Tools v10.0 QAPLIB and QAP facade.

   Provides pure immutable adapters mirroring OR-Tools `ReadQapProblemOrDie`
   paired with exact CP-SAT/MILP and Robust Tabu Search solvers, delegating
   100% to `Qap`, `CombOptCodec`, and `CombOptIo`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/util/qap_reader.h` (`QapProblem`).

   See also: `QAP`, `COMBOPT_CODEC`, `COMBOPT_IO` *)
signature ORTOOLS_QAP =
sig
  (* Termination status replicated from `Qap.status`. *)
  datatype status = datatype Qap.status

  (* QAPLIB problem aliasing `Qap.problem`. *)
  type qap_problem = Qap.problem

  (* QAP solution aliasing `Qap.solution`. *)
  type qap_solution = Qap.solution

  (* `parseQap text` parses QAPLIB text format under `CombOptLimits.default`.

     Raises: `CombOptError.Error` on malformed text or exceeded limits. *)
  val parseQap : string -> qap_problem

  (* `readQapFile path` reads a plain or `.gz` QAPLIB file under `CombOptLimits.default`.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on malformed text or exceeded limits. *)
  val readQapFile : string -> qap_problem

  (* `solveExact prob` solves QAP `prob` to exact optimality via `Qap.ExactCpSat`.

     Raises: `CombOptError.Error` on invalid models or exceeded exact order limits. *)
  val solveExact : qap_problem -> qap_solution

  (* `solveExactMilp prob` solves QAP `prob` to exact optimality via `Qap.ExactMilp`.

     Raises: `CombOptError.Error` on invalid models or exceeded exact order limits. *)
  val solveExactMilp : qap_problem -> qap_solution

  (* `solveTabu maxIters prob` runs deterministic Robust Tabu Search for up to `maxIters` iterations.

     Raises: `CombOptError.Error` on invalid options or models. *)
  val solveTabu : int -> qap_problem -> qap_solution

  (* `solveTabuWithRng maxIters rng prob` runs Robust Tabu Search using explicit `rng`.

     Raises: `CombOptError.Error` on invalid options or models. *)
  val solveTabuWithRng : int -> Random.gen -> qap_problem -> qap_solution * Random.gen

  (* `evaluate (prob, perm)` computes the exact quadratic objective of `perm` on `prob`.

     Raises: `CombOptError.Error` with `InvalidIndex` if `perm` is not a valid bijection. *)
  val evaluate : qap_problem * int vector -> IntInf.int

  (* `checkSolution (prob, sol)` independently verifies permutation validity and exact cost. *)
  val checkSolution : qap_problem * qap_solution -> Qap.check_report
end

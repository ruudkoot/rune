(* Pure zero-BDD CDCL propositional SAT solver core extracted from `lib/logic`.

   Provides 2-watched literals, 1-UIP conflict learning, VSIDS/EVSIDS, Luby and
   Glucose LBD restarts, incremental assumption solving, UNSAT core extraction,
   inprocessing (probing, vivification, subsumption, BVE), RUP/DRAT/LRAT proof
   logging, and bounded DIMACS CNF codecs.

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/sat/sat_solver.h`,
   `sat_inprocessing.h`, `vivification.h`, `sat_sweeping.h`, `sat_cnf_reader.h`;
   MiniSat / CaDiCaL / Glucose.

   See also: `SAT_ERROR`, `SAT_PB`, `SAT_MAX`, `SAT_PROOF` *)
signature SAT_CORE =
sig
  (* Signed 1-based literal (`+k` for variable `k >= 1`, `~k` for negation of `k`). *)
  type lit = int

  (* Disjunctive clause of signed literals. *)
  type clause = lit vector

  (* Compact propositional CNF formula with `numVars` variables and `clauses`. *)
  type cnf = {numVars : int, clauses : clause vector}

  (* Satisfying Boolean assignment mapping variable index `1..numVars` to `bool`. *)
  type model = (int * bool) list

  (* Checkable Reverse Unit Propagation (RUP) clause-addition refutation proof. *)
  type rup_proof = {lemmas : clause list}

  (* Single clause-addition or clause-deletion step in a DRAT proof. *)
  datatype drat_step =
      DratAdd of clause     (* Derive and append redundant clause by RUP/RAT. *)
    | DratDelete of clause  (* Remove redundant or subsumed clause from proof state. *)

  (* Single indexed addition or deletion step in an LRAT proof with hint IDs. *)
  datatype lrat_step =
      LratAdd of {id : int, clause : clause, hints : int list}
    | LratDelete of {id : int, deleteIds : int list}

  (* Refutation proof emitted when CDCL proves unsatisfiability. *)
  datatype proof =
      NoProof
    | ProofRup of rup_proof
    | ProofDrat of drat_step list
    | ProofLrat of lrat_step list

  (* Proof logging format requested from the CDCL solver. *)
  datatype proof_mode =
      LogNone  (* Disable proof recording for maximum solving throughput. *)
    | LogRup   (* Record RUP learned-clause lemmas. *)
    | LogDrat  (* Record DRAT addition and deletion steps. *)
    | LogLrat  (* Record indexed LRAT steps with unit-propagation resolution hints. *)

  (* Restart schedule policy for CDCL conflict search. *)
  datatype restart_policy =
      Luby of int                    (* Luby sequence scaled by base conflict unit. *)
    | GlucoseLbd of {window : int, ratio : real} (* Moving-average LBD restart trigger. *)
    | FixedInterval of int           (* Fixed conflict interval between restarts. *)

  (* Pre-allocation and search resource bounds guarding against adversarial inputs. *)
  type limits = {
    maxVars : int,          (* Maximum allowed propositional variables. *)
    maxClauses : int,       (* Maximum allowed input plus learned clauses. *)
    maxTotalLits : int,     (* Maximum total literal occurrences across input clauses. *)
    maxConflicts : int,     (* Maximum CDCL conflicts before returning `Unknown`. *)
    maxDecisions : int,     (* Maximum branching decisions before returning `Unknown`. *)
    maxBytes : IntInf.int   (* Maximum DIMACS or proof text byte length. *)
  }

  (* Configuration options for CDCL solving and inprocessing. *)
  type options = {
    restarts : restart_policy, (* Conflict restart policy. *)
    inprocessing : bool,       (* Enable probing, vivification, subsumption, and BVE. *)
    phaseSaving : bool,        (* Reuse last assigned polarity per variable on branch. *)
    proofMode : proof_mode,    (* Refutation proof recording format. *)
    limits : limits            (* Pre-allocation and search step limits. *)
  }

  (* CDCL verdict carrying a verifiable model, UNSAT proof/core, or resource reason. *)
  datatype result =
      Sat of {model : model, conflicts : int, decisions : int, propagations : int}
    | Unsat of {proof : proof, core : lit list, conflicts : int, decisions : int}
    | Unknown of {reason : string, conflicts : int, decisions : int}

  (* Immutable incremental CDCL solver snapshot supporting clause and assumption solving. *)
  type t

  (* Default SAT limits suitable for general optimization workloads. *)
  val defaultLimits : limits

  (* Tight SAT limits proven safe inside a 16 MiB fixed-heap VM. *)
  val strictLimits : limits

  (* Default CDCL options (`GlucoseLbd`, inprocessing and phase saving enabled, `LogNone`). *)
  val defaultOptions : options

  (* `validateLimits lim` checks that every numeric cap in `lim` is strictly positive.

     Raises: `SatError.Error` with `SatError.LimitExceeded` if any cap is `<= 0`. *)
  val validateLimits : limits -> unit

  (* `validateCnf lim cnf` verifies variable bounds and clause/literal caps of `cnf`.

     Raises: `SatError.Error` (`InvalidLiteral`, `InvalidFormula`, or `LimitExceeded`). *)
  val validateCnf : limits -> cnf -> unit

  (* `fromCnf opts cnf` validates `cnf` and constructs an immutable solver state.

     Raises: `SatError.Error` on invalid literals, options, or limits. *)
  val fromCnf : options -> cnf -> t

  (* `addClause (cl, st)` returns a new solver state extending `st` with clause `cl`.

     Raises: `SatError.Error` (`InvalidLiteral` or `LimitExceeded`). *)
  val addClause : clause * t -> t

  (* `solveWithAssumptions (assumptions, st)` solves `st` under unit assumption literals.

     When unsatisfiable, `#core` contains a subset of `assumptions` sufficient to derive conflict.

     Equivalents: OR-Tools `SatSolver::SolveWithAssumptions`; MiniSat `solve(assumps)`.

     Raises: `SatError.Error` (`InvalidLiteral`) if any assumption is out of range. *)
  val solveWithAssumptions : lit list * t -> result

  (* `solve opts cnf` solves `cnf` directly via CDCL under options `opts`.

     Equivalents: OR-Tools `SatSolver::Solve`; CaDiCaL `solve`.

     Raises: `SatError.Error` on invalid CNF, options, or limits. *)
  val solve : options -> cnf -> result

  (* `simplify opts cnf` runs bounded SAT preprocessing (UP, subsumption, probing, vivification, BVE).

     Raises: `SatError.Error` on invalid CNF, options, or limits. *)
  val simplify : options -> cnf -> cnf

  (* `verifyModel (cnf, m)` returns `true` iff `m` satisfies every clause of `cnf`. *)
  val verifyModel : cnf * model -> bool

  (* `parseDimacs lim text` parses DIMACS CNF text bounded by `lim`.

     Raises: `SatError.Error` (`CodecError`, `InvalidLiteral`, or `LimitExceeded`). *)
  val parseDimacs : limits -> string -> cnf

  (* `formatDimacs cnf` formats `cnf` in canonical DIMACS CNF text format. *)
  val formatDimacs : cnf -> string
end

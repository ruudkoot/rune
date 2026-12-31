(* Independent propositional refutation proof checkers and codecs.

   Verifies RUP, DRAT (Deletion Resolution Asymmetric Tautology), and linear-time
   LRAT refutation proofs emitted by `SatCore` and CP-SAT.

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/sat/drat_checker.h`,
   `ortools/sat/lrat_checker.h`; `drat-trim`; `cake_lpr`.

   See also: `SAT_ERROR`, `SAT_CORE` *)
signature SAT_PROOF =
sig
  (* Signed 1-based Boolean literal shared with `SatCore.lit`. *)
  type lit = SatCore.lit

  (* Disjunctive clause shared with `SatCore.clause`. *)
  type clause = SatCore.clause

  (* Propositional CNF formula shared with `SatCore.cnf`. *)
  type cnf = SatCore.cnf

  (* Structured verification outcome returned by proof checkers. *)
  datatype check_result =
      Valid of {stepsChecked : int}              (* Proof validly derives the empty clause. *)
    | Invalid of {stepIndex : int, reason : string} (* First failing proof step with diagnostic. *)

  (* `checkRup (cnf, pf)` independently verifies every RUP lemma in `pf` down to the empty clause.

     Equivalents: `Sat.verifyRupProof`. *)
  val checkRup : cnf * SatCore.rup_proof -> check_result

  (* `checkDrat (cnf, steps)` independently verifies a DRAT addition/deletion proof against `cnf`.

     Checks both RUP and asymmetric tautology (RAT) resolution conditions on every
     added clause and requires derivation of the empty clause.

     Equivalents: OR-Tools `DratChecker::Check`. *)
  val checkDrat : cnf * SatCore.drat_step list -> check_result

  (* `checkLrat (cnf, steps)` verifies an indexed LRAT proof against `cnf` using explicit hints.

     Equivalents: OR-Tools `LratChecker::Check`. *)
  val checkLrat : cnf * SatCore.lrat_step list -> check_result

  (* `parseDrat lim text` parses ASCII DRAT proof text bounded by `lim`.

     Raises: `SatError.Error` (`CodecError` or `LimitExceeded`). *)
  val parseDrat : SatCore.limits -> string -> SatCore.drat_step list

  (* `formatDrat steps` formats DRAT proof steps into canonical ASCII DRAT text. *)
  val formatDrat : SatCore.drat_step list -> string

  (* `parseLrat lim text` parses ASCII LRAT proof text bounded by `lim`.

     Raises: `SatError.Error` (`CodecError` or `LimitExceeded`). *)
  val parseLrat : SatCore.limits -> string -> SatCore.lrat_step list

  (* `formatLrat steps` formats LRAT proof steps into canonical ASCII LRAT text. *)
  val formatLrat : SatCore.lrat_step list -> string
end

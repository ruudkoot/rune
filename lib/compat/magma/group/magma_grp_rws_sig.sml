(* Magma V2.30 typed compatibility facades for groups defined by rewrite
   systems (`H83`) and automatic and hyperbolic groups (`H84`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H83` (`Groups Defined by Rewrite Systems`),
   `H84` (`Automatic Groups`). *)

(* Magma V2.30 rewrite-system group compatibility facade (`H83`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H83` (`Groups Defined by Rewrite Systems`),
   `RWSGroup`, `IsConfluent`, `Rules`, `Reduce`, `Order`. *)
signature MAGMA_GRP_RWS =
sig
  (* Explicit group-theory resource budget matching `GROUP_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  (* Finitely presented group handle (`FP_GROUP.t`, refined via `where type`). *)
  type fp_grp

  (* Group rewrite system handle (`RWS_GROUP.t`, refined via `where type`). *)
  type grp

  (* Reduction ordering tag (`RWS_GROUP.ordering`, refined via `where type`). *)
  type ordering

  (* Packed signed generator word. *)
  type word = int vector

  (* Oriented rewrite rule `{lhs, rhs}`. *)
  type rule = {lhs : word, rhs : word}

  (* `RWSGroup bdg (g, ord)` constructs and runs bounded Knuth-Bendix completion on `g`. *)
  val RWSGroup : budget -> fp_grp * ordering -> (grp, {system : grp, processedPairs : int}) MathError.decision

  (* `IsConfluent rws` returns `true` iff `rws` is confluent. *)
  val IsConfluent : grp -> bool

  (* `Rules rws` returns the oriented rewrite rules of `rws`. *)
  val Rules : grp -> rule list

  (* `Reduce (rws, w)` computes the normal form of `w` under `rws`. *)
  val Reduce : grp * word -> word

  (* `EqualWord (rws, u, v)` compares normal forms of `u` and `v`. *)
  val EqualWord : grp * word * word -> bool

  (* `OrderOpt bdg rws` returns `Decided (SOME |rws|)` if finite or `Decided NONE` if infinite. *)
  val OrderOpt : budget -> grp -> (IntInf.int option, int) MathError.decision
end

(* Magma V2.30 automatic and hyperbolic group compatibility facade (`H84`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H84` (`Automatic Groups`), `AutomaticGroup`,
   `WordAcceptor`, `GrowthFunction`, `Order`, `Reduce`, `IsHyperbolic`. *)
signature MAGMA_GRP_ATC =
sig
  (* Explicit group-theory resource budget matching `GROUP_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  (* Finitely presented group handle (`FP_GROUP.t`, refined via `where type`). *)
  type fp_grp

  (* Verified automatic group handle (`AUTO_HYP_GROUP.t`, refined via `where type`). *)
  type grp

  (* Word-acceptor DFA handle (`AUTO_HYP_GROUP.dfa`, refined via `where type`). *)
  type dfa

  (* Signed free-group word. *)
  type word = int vector

  (* Exact rational growth function `num(x) / den(x)` with ascending integer coefficients. *)
  type growth_series = {
    num : IntInf.int vector,
    den : IntInf.int vector
  }

  (* Small-cancellation certificate matching `AUTO_HYP_GROUP.small_cancel_cert`. *)
  type small_cancel_cert = {
    pieceBound : Rational.t,
    isCPrimeOneSixth : bool,
    dehnRules : (word * word) list
  }

  (* `AutomaticGroup bdg g` constructs and axiom-verifies a shortlex automatic structure for `g`. *)
  val AutomaticGroup : budget -> fp_grp -> (grp, int) MathError.decision

  (* `WordAcceptor ag` returns the minimized word-acceptor DFA of `ag`. *)
  val WordAcceptor : grp -> dfa

  (* `Reduce (ag, w)` computes the unique shortlex normal form of `w`. *)
  val Reduce : grp * word -> word

  (* `EqualWord (ag, u, v)` solves the exact word problem `u = v` in `ag`. *)
  val EqualWord : grp * word * word -> bool

  (* `OrderOpt ag` returns `SOME |ag|` if finite, else `NONE`. *)
  val OrderOpt : grp -> IntInf.int option

  (* `GrowthFunction ag` returns the exact rational growth series `{num, den}` of `ag`. *)
  val GrowthFunction : grp -> growth_series

  (* `GrowthCoeffs (ag, maxLen)` returns `[c_0, ..., c_maxLen]` of geodesic sphere sizes. *)
  val GrowthCoeffs : grp * int -> IntInf.int vector

  (* `IsHyperbolic bdg g` tests Gromov hyperbolicity via `C'(1/6)` and Dehn certification. *)
  val IsHyperbolic : budget -> fp_grp -> (bool, small_cancel_cert) MathError.decision
end

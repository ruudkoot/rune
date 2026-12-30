(* Automatic and hyperbolic groups (`H84`): word-difference automata, growth
   series, and small-cancellation `C'(1/6)` hyperbolicity.

   Builds Holt-Epstein word-difference automata and verified shortlex automatic
   structures, computes exact rational growth functions, and certifies Gromov
   hyperbolicity via `C'(1/6)` Dehn shortening rules.

   Area: Mathematics

   Equivalents: Magma V2.30 `H84` (`Automatic Groups`), `AutomaticGroup`,
   `WordAcceptor`, `GrowthFunction`, `Order`, `Reduce`, `IsHyperbolic`;
   GAP 4.12.1 `kbmag` (`AutomaticStructure`, `GrowthFunction`). *)
signature AUTO_HYP_GROUP =
sig
  (* ---- Types ---- *)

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
  type fp_group

  (* Group rewrite system handle (`RWS_GROUP.t`, refined via `where type`). *)
  type rws_group

  (* Signed free-group word (`+i` = `g_i`, `~i` = `g_i^-1`, `1 <= i <= n`). *)
  type word = int vector

  (* Immutable deterministic finite automaton over the signed generator alphabet. *)
  type dfa

  (* Exact rational growth function `num(x) / den(x)` as ascending integer coefficient vectors. *)
  type growth_series = {
    num : IntInf.int vector,
    den : IntInf.int vector
  }

  (* Verified shortlex automatic structure carrying word acceptor, word-difference DFA, and multipliers. *)
  type t

  (* Small-cancellation `C'(1/6)` analysis and Dehn shortening rules for a presentation. *)
  type small_cancel_cert = {
    pieceBound : Rational.t,         (* Maximum ratio `|piece| / |relator|` across all symmetrized relators. *)
    isCPrimeOneSixth : bool,         (* `true` iff `pieceBound < 1/6`, certifying Gromov hyperbolicity. *)
    dehnRules : (word * word) list   (* Length-reducing Dehn rewrite rules `u -> v` (`|v| < |u|`). *)
  }

  (* ---- Automatic structure construction and word problem ---- *)

  (* `automaticStructure bdg g` constructs and axiom-verifies a shortlex automatic structure for `g`.

     Returns `Decided autoStruct` when Holt-Epstein axioms verify, or `Undetermined` on FSA/rule budget cap.

     Equivalents: Magma V2.30 `AutomaticGroup`; GAP `AutomaticStructure`. *)
  val automaticStructure : budget -> fp_group -> (t, int) MathError.decision

  (* `fromRwsGroup bdg rws` derives a verified shortlex automatic structure from a confluent/partial `rws`. *)
  val fromRwsGroup : budget -> rws_group -> (t, int) MathError.decision

  (* `wordAcceptor ag` returns the minimized word-acceptor DFA accepting unique shortlex normal forms.

     Equivalents: Magma V2.30 `WordAcceptor`. *)
  val wordAcceptor : t -> dfa

  (* `dfaNumStates d` returns the number of states in `d`. *)
  val dfaNumStates : dfa -> int

  (* `dfaAccepts (d, w)` tests whether DFA `d` accepts word `w`. *)
  val dfaAccepts : dfa * word -> bool

  (* `dfaLanguageSize d` returns `SOME k` if `L(d)` is finite, or `NONE` if infinite. *)
  val dfaLanguageSize : dfa -> IntInf.int option

  (* `reduce (ag, w)` computes the unique shortlex normal form of `w` using `ag`.

     Equivalents: Magma V2.30 `Reduce`. *)
  val reduce : t * word -> word

  (* `equalWord (ag, u, v)` solves the exact word problem `u = v` in `ag`. *)
  val equalWord : t * word * word -> bool

  (* `orderOpt ag` returns `SOME |ag|` if finite, or `NONE` if infinite.

     Equivalents: Magma V2.30 `Order` on `GrpAtc`. *)
  val orderOpt : t -> IntInf.int option

  (* ---- Rational growth series and enumeration ---- *)

  (* `growthSeries ag` computes the exact rational growth function `sum |S_k| x^k = num(x)/den(x)`.

     Equivalents: Magma V2.30 `GrowthFunction`. *)
  val growthSeries : t -> growth_series

  (* `growthRatFunc ag` returns the rational growth function as a canonical `Rational.t RatFunc.rfrac`. *)
  val growthRatFunc : t -> Rational.t RatFunc.rfrac

  (* `growthCoeffs (ag, maxLen)` returns `[c_0, c_1, ..., c_maxLen]` counting elements of geodesic length `k`.

     Raises: `MathError.Error` with `Domain` if `maxLen < 0`. *)
  val growthCoeffs : t * int -> IntInf.int vector

  (* `enumerateWords bdg (ag, maxLen)` enumerates all accepted normal-form words of length `<= maxLen`.

     Raises: `MathError.Error` with `Domain` if `maxLen < 0` or `Budget` if count exceeds `#maxCosets bdg`. *)
  val enumerateWords : budget -> t * int -> word list

  (* ---- Small cancellation and Gromov hyperbolicity ---- *)

  (* `testSmallCancellation g` computes the symmetrized piece ratio `C'(lambda)` and Dehn rules for `g`. *)
  val testSmallCancellation : fp_group -> small_cancel_cert

  (* `isHyperbolic bdg g` certifies Gromov hyperbolicity when `C'(1/6)` or thin-triangle verification succeeds.

     Returns `Decided true` when certified hyperbolic, `Decided false` when a `Z^2` obstruction is proved,
     or `Undetermined` with the partial `small_cancel_cert`. *)
  val isHyperbolic : budget -> fp_group -> (bool, small_cancel_cert) MathError.decision

  (* `dehnReduce (cert, w)` greedily shortens `w` using Dehn rules in `cert` (exact word problem when `isCPrimeOneSixth`). *)
  val dehnReduce : small_cancel_cert * word -> word
end

(* Efficient propositional logic representations and solvers: Tseitin and
   standard CNF, DIMACS codec, classic DPLL, production CDCL (2-watched
   literals, 1-UIP, VSIDS, RUP proofs), and canonical hash-consed ROBDDs.

   Area: Logic *)
signature SAT =
sig
  (* Signed integer literal (`+k` for variable `k >= 1`, `~k` for negation of `k`). *)
  type lit = int

  (* Disjunctive clause of signed literals. *)
  type clause = lit vector

  (* Compact propositional CNF formula with `numVars` and `clauses`. *)
  type cnf = {numVars : int, clauses : clause vector}

  (* Satisfying Boolean assignment mapping variable index `1..numVars` to `bool`. *)
  type model = (int * bool) list

  (* Checkable Reverse Unit Propagation (RUP) clause-addition refutation proof for UNSAT. *)
  type rup_proof = {lemmas : clause list}

  (* Explicit binary-splitting & unit-propagation refutation tree emitted by classic DPLL. *)
  datatype dpll_proof =
      DpllConflict of int                                   (* Input clause index falsified under assignment. *)
    | DpllUnit of lit * int * dpll_proof                    (* Forced unit literal from clause index. *)
    | DpllSplit of int * dpll_proof * dpll_proof            (* Case split on variable: true branch, false branch. *)

  (* Solver resource caps preventing exponential blowup on hard instances. *)
  type solver_budget = {maxConflicts : int, maxDecisions : int}

  (* CDCL solver verdict with verifiable model or RUP refutation proof. *)
  datatype cdcl_result =
      CdclSat of model
    | CdclUnsat of rup_proof
    | CdclUnknown of string

  (* DPLL solver verdict with verifiable model or explicit DPLL refutation tree. *)
  datatype dpll_result =
      DpllSat of model
    | DpllUnsat of dpll_proof
    | DpllUnknown of string

  (* Mutable hash-consed Reduced Ordered Binary Decision Diagram manager with node cap. *)
  type bdd_mgr

  (* Opaque canonical ROBDD node handle belonging to a `bdd_mgr`. *)
  eqtype bdd_node

  (* Binary Boolean operator for `bddApply`. *)
  datatype bdd_op =
      BddAnd  (* Conjunction `a /\ b`. *)
    | BddOr   (* Disjunction `a \/ b`. *)
    | BddXor  (* Exclusive-or `a (+) b`. *)
    | BddImpl (* Implication `a -> b`. *)
    | BddIff  (* Biconditional `a <-> b`. *)

  (* Propositional signature-symbol mapping for lossless `Term.t <-> Cnf/Bdd` conversion. *)
  type prop_encoding = {
    sign : Signature.t,
    propSort : Signature.sort_id,
    topSym : Signature.symbol_id option,
    botSym : Signature.symbol_id option,
    notSym : Signature.symbol_id,
    andSym : Signature.symbol_id,
    orSym : Signature.symbol_id,
    xorSym : Signature.symbol_id option,
    implSym : Signature.symbol_id option,
    iffSym : Signature.symbol_id option
  }

  (* Default SAT solver budget (`100000` conflicts, `500000` decisions). *)
  val defaultBudget : solver_budget

  (* Maximum clauses permitted by `parseDimacs` (`1000000`). *)
  val maxDimacsClauses : int

  (* `validateCnf cnf` verifies variable bounds `1 <= |lit| <= numVars`.

     Raises: `Signature.LogicError` on zero literal or out-of-range variable index. *)
  val validateCnf : cnf -> unit

  (* `parseDimacs text` parses a standard DIMACS CNF string into `cnf`.

     Raises: `Signature.LogicError` on malformed header, out-of-range variable, or size cap exceeded. *)
  val parseDimacs : string -> cnf

  (* `toDimacs cnf` formats `cnf` in canonical DIMACS CNF text format. *)
  val toDimacs : cnf -> string

  (* `tseitinFromTerm (enc, tm)` converts a propositional `Term.t` to equisatisfiable CNF + var table. *)
  val tseitinFromTerm : prop_encoding * Term.t -> cnf * (Term.var * int) list

  (* `cnfToTerm (enc, varNames, cnf)` converts `cnf` back into a propositional `Term.t`. *)
  val cnfToTerm : prop_encoding * (int * Term.var) list * cnf -> Term.t

  (* `solveDpll bdg cnf` runs classic DPLL (unit propagation + pure literal) returning model or proof.

     Example: `case solveDpll defaultBudget {numVars = 1, clauses = Vector.fromList [Vector.fromList [1], Vector.fromList [~1]]} of DpllUnsat _ => true | _ => false` *)
  val solveDpll : solver_budget -> cnf -> dpll_result

  (* `solveCdcl bdg cnf` runs CDCL (2-watched literals, 1-UIP, VSIDS, Luby restarts, RUP proof). *)
  val solveCdcl : solver_budget -> cnf -> cdcl_result

  (* `verifyModel (cnf, m)` independently checks that `m` satisfies every clause of `cnf`. *)
  val verifyModel : cnf * model -> bool

  (* `verifyRupProof (cnf, pf)` independently verifies every RUP lemma in `pf` down to empty clause. *)
  val verifyRupProof : cnf * rup_proof -> bool

  (* `verifyDpllProof (cnf, pf)` independently verifies a `dpll_proof` refutation tree against `cnf`. *)
  val verifyDpllProof : cnf * dpll_proof -> bool

  (* `newBddMgr {maxNodes}` allocates a hash-consed ROBDD manager capped at `maxNodes`. *)
  val newBddMgr : {maxNodes : int} -> bdd_mgr

  (* `bddFalse mgr` returns the canonical false ROBDD terminal node. *)
  val bddFalse : bdd_mgr -> bdd_node

  (* `bddTrue mgr` returns the canonical true ROBDD terminal node. *)
  val bddTrue : bdd_mgr -> bdd_node

  (* `bddVar (mgr, varIdx)` returns the canonical ROBDD node for positive variable `varIdx >= 1`. *)
  val bddVar : bdd_mgr * int -> bdd_node

  (* `bddNot (mgr, n)` returns the ROBDD negation of `n`. *)
  val bddNot : bdd_mgr * bdd_node -> bdd_node

  (* `bddApply (mgr, oper, a, b)` computes the canonical ROBDD for `oper(a, b)`. *)
  val bddApply : bdd_mgr * bdd_op * bdd_node * bdd_node -> bdd_node

  (* `bddRestrict (mgr, n, varIdx, value)` computes Shannon cofactor `n[varIdx := value]`. *)
  val bddRestrict : bdd_mgr * bdd_node * int * bool -> bdd_node

  (* `bddExists (mgr, n, varIdx)` existentially quantifies `varIdx` out of `n`. *)
  val bddExists : bdd_mgr * bdd_node * int -> bdd_node

  (* `bddForall (mgr, n, varIdx)` universally quantifies `varIdx` out of `n`. *)
  val bddForall : bdd_mgr * bdd_node * int -> bdd_node

  (* `bddEquiv (a, b)` tests exact semantic equivalence in O(1) via canonical ROBDD identity. *)
  val bddEquiv : bdd_node * bdd_node -> bool

  (* `bddSatCount (mgr, n, numVars)` counts all satisfying assignments over `1..numVars` using `IntInf`. *)
  val bddSatCount : bdd_mgr * bdd_node * int -> IntInf.int

  (* `bddAnySat (mgr, n)` returns `SOME assignment` satisfying `n`, or `NONE` if `n` is false. *)
  val bddAnySat : bdd_mgr * bdd_node -> model option

  (* `bddFromTerm (mgr, enc, tm)` compiles a propositional `Term.t` into a canonical ROBDD + var map. *)
  val bddFromTerm : bdd_mgr * prop_encoding * Term.t -> bdd_node * (Term.var * int) list

  (* `bddToTerm (mgr, enc, varMap, n)` reads an ROBDD back into a propositional `Term.t`. *)
  val bddToTerm : bdd_mgr * prop_encoding * (int * Term.var) list * bdd_node -> Term.t

  (* `bddNodeCount mgr` returns the total number of unique nodes currently allocated in `mgr`. *)
  val bddNodeCount : bdd_mgr -> int
end

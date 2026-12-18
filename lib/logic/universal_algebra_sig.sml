(* Many-sorted Sigma-algebras, homomorphic term evaluation, finite countermodel
   checking and search, explainable congruence closure, and verifiable Birkhoff
   equational proof trees.

   Area: Logic and solvers *)
signature UNIVERSAL_ALGEBRA =
sig
  (* A finite many-sorted Sigma-algebra with carrier elements `0 .. size(s)-1` per sort. *)
  type finite_algebra

  (* Valuation mapping first-order variables to carrier indices of their sort. *)
  type env = (Term.var * int) list

  (* Counterexample valuation refuting an equation on a `finite_algebra`. *)
  type counterexample = {
    algebra : finite_algebra,
    assignment : env,
    lhsValue : int,
    rhsValue : int
  }

  (* Immutable ground congruence-closure state supporting explainable equality proofs. *)
  type cc_state

  (* Proof tree for ground equality derived by congruence closure. *)
  datatype cc_proof =
      CcRefl of Term.t                         (* Reflexivity `t = t`. *)
    | CcInput of int * Term.t * Term.t         (* Asserted ground equation `#idx: a = b`. *)
    | CcSym of cc_proof                        (* Symmetry `b = a` from `a = b`. *)
    | CcTrans of cc_proof * cc_proof           (* Transitivity `a = c` from `a = b` and `b = c`. *)
    | CcCong of Signature.symbol_id * cc_proof list (* Congruence `f(a1..an) = f(b1..bn)`. *)

  (* Explicit Birkhoff (1935) equational deduction proof tree over named axioms. *)
  datatype birkhoff_proof =
      BRefl of Term.t                                   (* Reflexivity `t = t`. *)
    | BSym of birkhoff_proof                            (* Symmetry `t = s` from `s = t`. *)
    | BTrans of birkhoff_proof * birkhoff_proof         (* Transitivity `s = u` from `s = t`, `t = u`. *)
    | BCong of Signature.symbol_id * birkhoff_proof list (* Congruence `f(s1..sn) = f(t1..tn)`. *)
    | BSubst of Term.subst * birkhoff_proof             (* Substitution instance `sigma(s) = sigma(t)`. *)
    | BAxiom of string * Term.equation                  (* Named equational axiom from the axiom set. *)

  (* Maximum total variable-assignment tuples checked in one finite evaluation (`500000`). *)
  val maxFiniteAssignments : int

  (* `makeFiniteAlgebra spec` builds a validated finite many-sorted Sigma-algebra.

     Raises: `Signature.LogicError` if any sort carrier is empty or any operation table has wrong shape. *)
  val makeFiniteAlgebra : {
    name : string,
    sign : Signature.t,
    carriers : (Signature.sort_id * string vector) list,
    operations : (Signature.symbol_id * (int list -> int)) list
  } -> finite_algebra

  (* `algebraName alg` returns the display name of `alg`. *)
  val algebraName : finite_algebra -> string

  (* `carrierSize (alg, sort)` returns the finite carrier cardinality of `sort` in `alg`. *)
  val carrierSize : finite_algebra * Signature.sort_id -> int

  (* `elementName (alg, sort, elem)` returns the printable name of carrier element `elem`. *)
  val elementName : finite_algebra * Signature.sort_id * int -> string

  (* `evalTerm (alg, env, tm)` evaluates `tm` homomorphically in `alg` under `env`.

     Raises: `Signature.LogicError` on unbound variable, out-of-range element, or ill-sorted term. *)
  val evalTerm : finite_algebra * env * Term.t -> int

  (* `checkEquationFinite (alg, eq)` checks whether `eq` holds universally in `alg`.

     Returns `NONE` if valid in `alg`, or `SOME counterexample` otherwise. *)
  val checkEquationFinite : finite_algebra * Term.equation -> counterexample option

  (* `findCountermodel spec` searches finite algebras up to `#maxDomainSize spec` refuting `#goal spec`.

     Finds a finite model satisfying all `#axioms spec` while falsifying `#goal spec`, within `#maxStates spec`. *)
  val findCountermodel : {
    sign : Signature.t,
    axioms : Term.equation list,
    goal : Term.equation,
    maxDomainSize : int,
    maxStates : int
  } -> counterexample option

  (* `ccEmpty sig0` creates an empty congruence-closure state over `sig0`. *)
  val ccEmpty : Signature.t -> cc_state

  (* `ccAssert (st, a, b)` asserts ground equation `a = b` and propagates congruences.

     Raises: `Signature.LogicError` if `a` and `b` are non-ground or have mismatched sorts. *)
  val ccAssert : cc_state * Term.t * Term.t -> cc_state

  (* `ccAreEqual (st, a, b)` tests whether `a = b` follows from asserted ground equations.

     Example: `let val (s, i) = Signature.addSort (Signature.empty, "i") val (s, a) = Signature.addSymbol (s, {name = "a", argSorts = [], resultSort = i, props = [], syntax = NONE}) val (s, b) = Signature.addSymbol (s, {name = "b", argSorts = [], resultSort = i, props = [], syntax = NONE}) val st = ccAssert (ccEmpty s, Term.mkConst a, Term.mkConst b) in ccAreEqual (st, Term.mkConst b, Term.mkConst a) end` *)
  val ccAreEqual : cc_state * Term.t * Term.t -> bool

  (* `ccExplain (st, a, b)` returns `SOME proof` justifying `a = b` in `st`, or `NONE`. *)
  val ccExplain : cc_state * Term.t * Term.t -> cc_proof option

  (* `verifyCcProof (sig0, inputs, pf)` independently checks `pf` and returns its proved `(lhs, rhs)`.

     Raises: `Signature.LogicError` if any inference step in `pf` is invalid. *)
  val verifyCcProof : Signature.t * Term.equation vector * cc_proof -> Term.equation

  (* `verifyBirkhoffProof (sig0, axioms, pf)` checks `pf` against named `axioms` and returns `(lhs, rhs)`.

     Raises: `Signature.LogicError` if any Birkhoff rule application is ill-sorted or invalid. *)
  val verifyBirkhoffProof : Signature.t * (string * Term.equation) list * birkhoff_proof -> Term.equation
end

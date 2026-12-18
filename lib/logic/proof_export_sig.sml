(* Pure-text proof and graph exporters: Rocq / Coq 9.3.0 `.v` proof scripts
   for equational, rewrite, propositional, and lambda proofs, plus Graphviz DOT
   diagrams for FOL refutations, Kripke models, ROBDDs, and congruence graphs.

   Area: Logic and solvers *)
signature PROOF_EXPORT =
sig
  (* `birkhoffToRocq spec` emits a self-contained Rocq/Coq 9.3.0 `.v` file checking `#proof spec`.

     The emitted `.v` script compiles directly with `coqc` without external Coq libraries.

     Example: `let val (s, i) = Signature.addSort (Signature.empty, "i") val x = Term.Var (Term.mkVar ("x", i)) val v = birkhoffToRocq {theoremName = "id_refl", sign = s, axioms = [], proof = UniversalAlgebra.BRefl x} in String.isSubstring "Theorem id_refl" v end` *)
  val birkhoffToRocq : {
    theoremName : string,
    sign : Signature.t,
    axioms : (string * Term.equation) list,
    proof : UniversalAlgebra.birkhoff_proof
  } -> string

  (* `rewriteToRocq spec` emits a Rocq/Coq 9.3.0 `.v` proof checking a `Rewrite.rewrite_proof`. *)
  val rewriteToRocq : {
    theoremName : string,
    trs : Rewrite.trs,
    proof : Rewrite.rewrite_proof
  } -> string

  (* `eqProofToRocq spec` emits a Rocq/Coq 9.3.0 `.v` proof checking a `Completion.eq_proof`. *)
  val eqProofToRocq : {
    theoremName : string,
    sign : Signature.t,
    rules : Rewrite.rule list,
    unorientable : Term.equation list,
    proof : Completion.eq_proof
  } -> string

  (* `satRupToRocq spec` emits a Rocq/Coq 9.3.0 `.v` proof checking a propositional RUP refutation. *)
  val satRupToRocq : {
    theoremName : string,
    cnf : Sat.cnf,
    proof : Sat.rup_proof
  } -> string

  (* `hoBetaEtaToRocq spec` emits a Rocq/Coq 9.3.0 `.v` proof verifying beta-eta equality of `lhs` and `rhs`. *)
  val hoBetaEtaToRocq : {
    theoremName : string,
    hoSig : HoTerm.ho_sig,
    lhs : HoTerm.t,
    rhs : HoTerm.t
  } -> string

  (* `folProofToDot (sig0, pf)` renders a `Fol.refutation_proof` derivation DAG in Graphviz DOT format. *)
  val folProofToDot : Signature.t * Fol.refutation_proof -> string

  (* `kripkeModelToDot model` renders a finite `Modal.kripke_model` as a labelled Graphviz DOT graph. *)
  val kripkeModelToDot : Modal.kripke_model -> string

  (* `bddToDot (mgr, varNames, root)` renders a canonical ROBDD subgraph rooted at `root` in DOT format. *)
  val bddToDot : Bdd.manager * (int * string) list * Bdd.node -> string

  (* `rewriteProofToDot (sig0, pf)` renders a rewrite reduction chain in Graphviz DOT format. *)
  val rewriteProofToDot : Signature.t * Rewrite.rewrite_proof -> string
end

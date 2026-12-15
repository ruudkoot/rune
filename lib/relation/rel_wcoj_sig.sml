(* CSR-flat sorted multi-column tries, Veldhuizen Leapfrog Triejoin (WCOJ) for
   AGM-optimal cyclic multi-way joins, and stratified semi-naive Datalog
   fixpoint evaluation.

   Area: Databases *)
signature REL_WCOJ =
sig
  (* ---- CSR-Flat Multi-Column Tries ---- *)

  (* Compact sorted multi-column trie over totally ordered values `'v`. *)
  type 'v trie

  (* Join atom pairing a trie with variable names for each trie level. *)
  type 'v atom

  (* `fromTuples {arity, ord, tuples}` builds a deduplicated CSR-flat trie of `arity`-tuples ordered by `ord`. *)
  val fromTuples : {arity : int, ord : 'v OrdHash.t, tuples : 'v vector list} -> 'v trie

  (* `toTuples tr` extracts all tuples of `tr` in lexicographic order. *)
  val toTuples : 'v trie -> 'v vector list

  (* `trieSize tr` returns the number of tuples in `tr`. *)
  val trieSize : 'v trie -> int

  (* `trieArity tr` returns the column count of `tr`. *)
  val trieArity : 'v trie -> int

  (* `permute (perm, tr)` reorders trie levels according to permutation `perm` (lazily cached per `tr`). *)
  val permute : int list * 'v trie -> 'v trie

  (* ---- Leapfrog Triejoin (WCOJ) ---- *)

  (* `atom (tr, vars)` binds trie `tr` to join variable names `vars`. *)
  val atom : 'v trie * string list -> 'v atom

  (* `wcoj {vars, atoms}` computes the AGM-optimal multi-way join over `atoms` in variable order `vars`. *)
  val wcoj : {vars : string list, atoms : 'v atom list} -> 'v trie

  (* `wcojCount {vars, atoms}` counts matching join tuples without materializing the output trie. *)
  val wcojCount : {vars : string list, atoms : 'v atom list} -> int

  (* `wcojRel {atoms, varOrder}` executes Leapfrog Triejoin directly across `Rel.t` relations, binding each relation's columns to `varOrder`. *)
  val wcojRel : {atoms : (string list * Rel.t) list, varOrder : string list} -> Rel.t

  (* ---- Stratified Semi-Naive Datalog ---- *)

  (* Datalog rule term: either a join variable or a constant `'v`. *)
  datatype 'v term =
      Var of string     (* Logic variable bound across body atoms. *)
    | Const of 'v       (* Ground constant value. *)

  (* Body literal (positive or stratified negated atom). *)
  datatype 'v literal =
      Pos of string * 'v term list   (* Positive relation atom `p(t1, ..., tk)`. *)
    | Neg of string * 'v term list   (* Stratified negated atom `not p(t1, ..., tk)`. *)

  (* Horn rule `head :- body`. *)
  type 'v rule = {
    headPred : string,        (* Derived IDB predicate name. *)
    headArgs : 'v term list,  (* Head arguments (range-restricted). *)
    body : 'v literal list    (* Conjunction of positive and stratified negative literals. *)
  }

  (* Evaluation statistics for a Datalog fixpoint run. *)
  type datalog_stats = {
    strata : int,     (* Number of stratification layers evaluated. *)
    iterations : int, (* Total semi-naive fixpoint iterations executed. *)
    ruleEvals : int   (* Total rule firings executed. *)
  }

  (* Raised on unstratifiable negative recursion or non-range-restricted rules. *)
  exception DatalogError of string

  (* `evalSemiNaive {ord, edb, rules, maxIters}` computes the minimal stratified model of `rules` over base relations `edb` using semi-naive delta evaluation.

     Raises: `DatalogError` on unstratifiable cycles, safety violations, or if `maxIters` is exceeded. *)
  val evalSemiNaive : {ord : 'v OrdHash.t, edb : (string * 'v trie) list,
                       rules : 'v rule list, maxIters : int}
                      -> (string * 'v trie) list * datalog_stats

  (* `transitiveClosure {edges, srcCol, dstCol, maxIters}` computes the transitive closure of directed edge relation `edges` directly over `Rel.t`. *)
  val transitiveClosure : {edges : Rel.t, srcCol : 'v RelCol.col,
                           dstCol : 'v RelCol.col, maxIters : int} -> Rel.t
end

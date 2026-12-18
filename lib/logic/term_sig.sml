(* Binder-free many-sorted first-order terms, positions, equations, and
   substitutions for unification, rewriting, completion, and clausal ATP.

   Area: Logic and solvers *)
signature TERM =
sig
  (* First-order sorted variable identified by name, integer index, and sort. *)
  type var = {name : string, index : int, sort : Signature.sort_id}

  (* Binder-free many-sorted first-order term AST. *)
  datatype t =
      Var of var                           (* Sorted variable. *)
    | App of Signature.symbol_id * t list  (* Function or constant application `f(t1, ..., tn)`. *)

  (* Oriented or unoriented equational pair `lhs = rhs` of matching sorts. *)
  type equation = t * t

  (* Tree position as a 0-based child index path from the root (`[]` is root). *)
  type pos = int list

  (* Finite deterministic mapping from `var` to `t`. *)
  type subst

  (* Maximum nesting depth permitted in validated terms (`512`). *)
  val maxTermDepth : int

  (* Maximum total node count permitted in validated terms (`200000`). *)
  val maxTermNodes : int

  (* `mkVar (name, sort)` builds a variable with index `0` and sort `sort`.

     Example: `let val (_, i) = Signature.addSort (Signature.empty, "i") val v = mkVar ("x", i) in #index v = 0 end` *)
  val mkVar : string * Signature.sort_id -> var

  (* `mkConst sym` builds a nullary constant application `App (sym, [])`. *)
  val mkConst : Signature.symbol_id -> t

  (* `compareVar (a, b)` defines a deterministic total order on `var`. *)
  val compareVar : var * var -> order

  (* `compare (a, b)` defines a deterministic total order on `t`. *)
  val compare : t * t -> order

  (* `equal (a, b)` tests structural equality of two first-order terms. *)
  val equal : t * t -> bool

  (* `sortOf (sig0, tm)` checks well-sortedness of `tm` under `sig0` and returns its result sort.

     Raises: `Signature.LogicError` on arity/sort mismatch or depth/node-cap violation. *)
  val sortOf : Signature.t * t -> Signature.sort_id

  (* `validate (sig0, tm)` verifies well-sortedness and DoS depth/node bounds for `tm`.

     Raises: `Signature.LogicError` if `tm` is ill-sorted or exceeds resource limits. *)
  val validate : Signature.t * t -> unit

  (* `size tm` returns the total number of variable and application nodes in `tm`.

     Example: `let val (_, i) = Signature.addSort (Signature.empty, "i") in size (Var (mkVar ("x", i))) = 1 end` *)
  val size : t -> int

  (* `depth tm` returns the maximum root-to-leaf nesting depth of `tm`. *)
  val depth : t -> int

  (* `vars tm` returns all distinct variables occurring in `tm` in sorted order. *)
  val vars : t -> var list

  (* `isGround tm` returns `true` iff `tm` contains no variables. *)
  val isGround : t -> bool

  (* `occurs (v, tm)` returns `true` iff variable `v` occurs anywhere inside `tm`. *)
  val occurs : var * t -> bool

  (* `positions tm` returns all valid tree positions of `tm` in preorder. *)
  val positions : t -> pos list

  (* `nonVarPositions tm` returns all non-variable tree positions of `tm` in preorder. *)
  val nonVarPositions : t -> pos list

  (* `subtermAt (tm, p)` retrieves the subterm at position `p`.

     Raises: `Signature.LogicError` if `p` is out of bounds. *)
  val subtermAt : t * pos -> t

  (* `replaceAt (tm, p, replacement)` replaces the subterm at `p` with `replacement`.

     Raises: `Signature.LogicError` if `p` is out of bounds. *)
  val replaceAt : t * pos * t -> t

  (* The empty identity substitution. *)
  val emptySubst : subst

  (* `singletonSubst (v, tm)` builds a substitution mapping `v` to `tm`. *)
  val singletonSubst : var * t -> subst

  (* `substFromList bindings` builds a substitution from `(var * t)` pairs.

     Raises: `Signature.LogicError` on duplicate distinct bindings for the same variable. *)
  val substFromList : (var * t) list -> subst

  (* `substToList sub` returns the canonical sorted binding list of `sub`. *)
  val substToList : subst -> (var * t) list

  (* `substDomain sub` returns the sorted list of variables bound by `sub`. *)
  val substDomain : subst -> var list

  (* `lookupSubst (sub, v)` returns `SOME tm` if `v` is bound in `sub`. *)
  val lookupSubst : subst * var -> t option

  (* `extendSubst (sub, v, tm)` inserts or updates `v |-> tm` in `sub`. *)
  val extendSubst : subst * var * t -> subst

  (* `applySubst (sub, tm)` applies `sub` simultaneously to all variables in `tm`.

     Raises: `Signature.LogicError` if the result exceeds `maxTermNodes` or `maxTermDepth`. *)
  val applySubst : subst * t -> t

  (* `composeSubst (s2, s1)` computes `s2 o s1` such that `apply (s2 o s1, t) = apply (s2, apply (s1, t))`. *)
  val composeSubst : subst * subst -> subst

  (* `restrictSubst (sub, vs)` restricts `sub` to bindings whose variable is in `vs`. *)
  val restrictSubst : subst * var list -> subst

  (* `renameApart (avoidVars, tm)` renames all variables in `tm` disjoint from `avoidVars`. *)
  val renameApart : var list * t -> t * subst

  (* `isRenaming sub` returns `true` iff `sub` is a bijective variable-to-variable map. *)
  val isRenaming : subst -> bool

  (* `variant (a, b)` returns `true` iff `a` and `b` are equal up to bijective variable renaming. *)
  val variant : t * t -> bool
end

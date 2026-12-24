(* Immutable hierarchical parameter trees (`'a t`) and traced variable trees
   (`'a var_tree`) with dot-separated PyTorch/Safetensors keys, `Autograd`
   differentiation, and `.npy` directory checkpointing.

   External equivalents: JAX PyTree, Equinox Module trees, PyTorch `state_dict`.

   Area: Machine learning, NLP, and vision *)
signature PARAM_TREE =
sig
  (* Immutable ordered map from dot-separated parameter paths to `'a Tensor.t` leaves. *)
  type 'a t

  (* Immutable ordered map from dot-separated parameter paths to `'a Autograd.var` leaves. *)
  type 'a var_tree

  (* ---- Construction & Basic Queries ---- *)

  (* Empty parameter tree. *)
  val empty : 'a t

  (* `isEmpty tree` returns `true` iff `tree` contains no parameters. *)
  val isEmpty : 'a t -> bool

  (* `singleton (key, tensor)` builds a single-entry parameter tree.

     Raises: `NnError` with `InvalidArgument` if `key` is invalid. *)
  val singleton : string * 'a Tensor.t -> 'a t

  (* `fromList kvs` constructs a parameter tree from `(key, tensor)` pairs.

     Raises: `NnError` with `InvalidArgument` if any key is invalid. *)
  val fromList : (string * 'a Tensor.t) list -> 'a t

  (* `toList tree` returns `(key, tensor)` pairs in ascending lexicographic key order. *)
  val toList : 'a t -> (string * 'a Tensor.t) list

  (* `keys tree` returns all parameter keys in ascending lexicographic order. *)
  val keys : 'a t -> string list

  (* `size tree` returns the number of parameter leaves in `tree`. *)
  val size : 'a t -> int

  (* `mem (tree, key)` returns `true` iff `key` is present in `tree`. *)
  val mem : 'a t * string -> bool

  (* `find (tree, key)` returns `SOME tensor` if `key` is present, else `NONE`. *)
  val find : 'a t * string -> 'a Tensor.t option

  (* `lookup (tree, key)` returns the tensor bound to `key`.

     Raises: `NnError` with `MissingParameter` if `key` is absent. *)
  val lookup : 'a t * string -> 'a Tensor.t

  (* `insert (tree, key, tensor)` binds `key` to `tensor`, replacing any prior entry.

     Raises: `NnError` with `InvalidArgument` if `key` is invalid. *)
  val insert : 'a t * string * 'a Tensor.t -> 'a t

  (* `remove (tree, key)` returns `tree` with `key` removed (unchanged if absent). *)
  val remove : 'a t * string -> 'a t

  (* ---- Hierarchical Subtrees, Merging & Traversals ---- *)

  (* `prefix p tree` prepends `"p."` to every key in `tree` (no-op when `p = ""`).

     Raises: `NnError` with `InvalidArgument` if `p` is non-empty and invalid. *)
  val prefix : string -> 'a t -> 'a t

  (* `subTree p tree` extracts keys under `"p."` with the prefix stripped (whole tree if `p = ""`).

     Raises: `NnError` with `InvalidArgument` if `p` is non-empty and invalid. *)
  val subTree : string -> 'a t -> 'a t

  (* `merge (a, b)` combines two parameter trees with disjoint keys.

     Raises: `NnError` with `InvalidArgument` if `a` and `b` share any key. *)
  val merge : 'a t * 'a t -> 'a t

  (* `mergeWith f (a, b)` combines `a` and `b`, resolving colliding keys via `f (va, vb)`. *)
  val mergeWith : ('a Tensor.t * 'a Tensor.t -> 'a Tensor.t) -> 'a t * 'a t -> 'a t

  (* `map f tree` applies `f` to every tensor leaf in ascending key order. *)
  val map : ('a Tensor.t -> 'b Tensor.t) -> 'a t -> 'b t

  (* `mapi f tree` applies `f (key, tensor)` to every leaf in ascending key order. *)
  val mapi : (string * 'a Tensor.t -> 'b Tensor.t) -> 'a t -> 'b t

  (* `map2 f (a, b)` combines matching leaves of `a` and `b` using `f`.

     Raises: `NnError` with `MissingParameter` if `a` and `b` have different key sets. *)
  val map2 : ('a Tensor.t * 'b Tensor.t -> 'c Tensor.t) -> 'a t * 'b t -> 'c t

  (* `fold f init tree` folds `f (key, tensor, acc)` in ascending key order. *)
  val fold : (string * 'a Tensor.t * 'b -> 'b) -> 'b -> 'a t -> 'b

  (* `filter p tree` retains entries for which `p (key, tensor)` is `true`. *)
  val filter : (string * 'a Tensor.t -> bool) -> 'a t -> 'a t

  (* ---- Statistics, Casting & Dynamic Interop ---- *)

  (* `numParams tree` returns the total scalar element count across all leaves. *)
  val numParams : 'a t -> IntInf.int

  (* `totalBytes tree` returns the total unboxed storage byte size across all leaves. *)
  val totalBytes : 'a t -> IntInf.int

  (* `globalNorm tree` computes the overflow-safe Euclidean 2-norm across all leaves. *)
  val globalNorm : 'a t -> real

  (* `cast dt tree` casts every tensor leaf in `tree` to target dtype `dt`. *)
  val cast : 'b TensorDtype.dtype -> 'a t -> 'b t

  (* `toDynList tree` packs all leaves into `(key, DynTensor.t)` pairs in key order. *)
  val toDynList : 'a t -> (string * DynTensor.t) list

  (* `fromDynList dt kvs` unpacks dynamic tensors matching witness `dt` into a `ParamTree`.

     Raises: `NnError` with `DtypeMismatch` or `InvalidArgument` on mismatch or bad keys. *)
  val fromDynList : 'a TensorDtype.dtype -> (string * DynTensor.t) list -> 'a t

  (* ---- Traced Variable Trees & Autograd Differentiation ---- *)

  (* `toVarTree tape tree` registers every leaf of `tree` as a tracked `Autograd.var` on `tape`.

     Raises: `AutogradError` if `tape` is closed or any leaf dtype is non-float. *)
  val toVarTree : Autograd.tape -> 'a t -> 'a var_tree

  (* `constVarTree tree` wraps every leaf of `tree` as an untracked `Autograd.const`. *)
  val constVarTree : 'a t -> 'a var_tree

  (* `fromVarTree vt` extracts the primal `'a Tensor.t` from every variable in `vt`. *)
  val fromVarTree : 'a var_tree -> 'a t

  (* `varKeys vt` returns all keys in `vt` in ascending lexicographic order. *)
  val varKeys : 'a var_tree -> string list

  (* `findVar (vt, key)` returns `SOME var` if `key` is in `vt`, else `NONE`. *)
  val findVar : 'a var_tree * string -> 'a Autograd.var option

  (* `lookupVar (vt, key)` returns the `Autograd.var` bound to `key` in `vt`.

     Raises: `NnError` with `MissingParameter` if `key` is absent. *)
  val lookupVar : 'a var_tree * string -> 'a Autograd.var

  (* `prefixVar p vt` prepends `"p."` to every key in `vt` (no-op when `p = ""`).

     Raises: `NnError` with `InvalidArgument` if `p` is non-empty and invalid. *)
  val prefixVar : string -> 'a var_tree -> 'a var_tree

  (* `subVarTree p vt` extracts variable leaves under `"p."` with the prefix stripped.

     Raises: `NnError` with `InvalidArgument` if `p` is non-empty and invalid. *)
  val subVarTree : string -> 'a var_tree -> 'a var_tree

  (* `mergeVar (a, b)` combines two disjoint `var_tree` maps.

     Raises: `NnError` with `InvalidArgument` if `a` and `b` share any key. *)
  val mergeVar : 'a var_tree * 'a var_tree -> 'a var_tree

  (* `mapVar f vt` applies `f` to every variable leaf in `vt`. *)
  val mapVar : ('a Autograd.var -> 'b Autograd.var) -> 'a var_tree -> 'b var_tree

  (* `valueAndGradTree f params` computes `(loss, gradTree)` by differentiating `f` over `params`.

     Raises: `AutogradError` if `f` does not produce a scalar float loss or `params` is non-float. *)
  val valueAndGradTree : ('a var_tree -> 'a Autograd.var) -> 'a t -> 'a Tensor.t * 'a t

  (* `gradTree f params` computes the gradient `ParamTree` of scalar-valued `f` at `params`.

     Raises: `AutogradError` if `f` does not produce a scalar float loss or `params` is non-float. *)
  val gradTree : ('a var_tree -> 'a Autograd.var) -> 'a t -> 'a t

  (* ---- Native `.npy` Directory Checkpointing ---- *)

  (* `saveNpyDir dir tree` saves `tree` as `.npy` files plus "manifest.tsv" inside `dir`.

     Raises: `NnError` with `IoError` or `UnsupportedOp` if writing fails or a dtype is boxed. *)
  val saveNpyDir : string -> 'a t -> unit

  (* `loadNpyDir dt dir` loads a `.npy` checkpoint directory matching witness `dt`.

     Raises: `NnError` with `IoError`, `FormatError`, `DtypeMismatch`, or `LimitExceeded`. *)
  val loadNpyDir : 'a TensorDtype.dtype -> string -> 'a t
end

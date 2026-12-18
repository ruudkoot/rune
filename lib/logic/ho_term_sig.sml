(* Simply-typed higher-order signatures and locally nameless lambda terms
   supporting HOL, quantified FOL, lambda calculus, beta-eta normalization,
   and lossless embeddings from binder-free first-order terms.

   Area: Logic and solvers *)
signature HO_TERM =
sig
  (* Church simple type built over first-order base sorts and function arrows. *)
  datatype ty =
      Base of Signature.sort_id (* Base sort type (e.g. individuals `i` or booleans `o`). *)
    | Arrow of ty * ty          (* Right-associative function type `a -> b`. *)

  (* Opaque higher-order constant symbol identifier. *)
  eqtype ho_sym_id

  (* Free variable carrying display name, index, and simple type. *)
  type ho_var = {name : string, index : int, ty : ty}

  (* Metavariable (logic unification variable) for higher-order pattern unification. *)
  type meta_var = {name : string, index : int, ty : ty}

  (* Concrete binder notation specification (e.g. `forall x : i. P x`, `\x. t`). *)
  type binder_spec = {
    keyword : string,
    unicodeKeyword : string option,
    separator : string,
    precedence : int
  }

  (* Immutable declaration metadata for one higher-order constant. *)
  type ho_sym_info = {
    id : ho_sym_id,
    name : string,
    ty : ty,
    syntax : Signature.syntax_spec option,
    binder : binder_spec option
  }

  (* Immutable simply-typed higher-order signature extending a base `Signature.t`. *)
  type ho_sig

  (* Locally nameless higher-order term (de Bruijn indices for bound vars, named free/meta vars). *)
  datatype t =
      Bound of int                 (* Locally bound de Bruijn index (`0` = innermost lambda). *)
    | Free of ho_var               (* Named free variable. *)
    | Meta of meta_var             (* Logic metavariable solved by higher-order unification. *)
    | Const of ho_sym_id           (* Declared higher-order constant. *)
    | Lam of string * ty * t       (* Lambda abstraction carrying hint name, domain type, body. *)
    | App of t * t                 (* Curried higher-order application `f x`. *)

  (* Finite substitution over metavariables (`meta_var |-> t`). *)
  type meta_subst

  (* Maximum beta-reduction steps allowed in a single normalization call (`200000`). *)
  val maxBetaSteps : int

  (* `mkArrow (args, res)` folds `args` right-associatively into `a1 -> ... -> an -> res`.

     Example: `let val (_, i) = Signature.addSort (Signature.empty, "i") in mkArrow ([Base i], Base i) = Arrow (Base i, Base i) end` *)
  val mkArrow : ty list * ty -> ty

  (* `splitArrow ty` splits a curried arrow type into `(argTypes, finalResultType)`. *)
  val splitArrow : ty -> ty list * ty

  (* `compareTy (a, b)` defines a deterministic total order on `ty`. *)
  val compareTy : ty * ty -> order

  (* `fromFoSig foSig` lifts every sort and first-order symbol of `foSig` into a `ho_sig`. *)
  val fromFoSig : Signature.t -> ho_sig

  (* `foSig hs` returns the underlying first-order base signature of `hs`. *)
  val foSig : ho_sig -> Signature.t

  (* `addSort (hs, name)` adds a new base sort to `hs`. *)
  val addSort : ho_sig * string -> ho_sig * Signature.sort_id

  (* `addConst (hs, spec)` declares a higher-order constant with optional mixfix or binder syntax.

     Raises: `Signature.LogicError` on duplicate name, unknown sort, or invalid binder type. *)
  val addConst : ho_sig * {
    name : string,
    ty : ty,
    syntax : Signature.syntax_spec option,
    binder : binder_spec option
  } -> ho_sig * ho_sym_id

  (* `findConst (hs, name)` looks up a higher-order constant by name. *)
  val findConst : ho_sig * string -> ho_sym_id option

  (* `requireConst (hs, name)` returns the `ho_sym_id` for `name` or raises `Signature.LogicError`. *)
  val requireConst : ho_sig * string -> ho_sym_id

  (* `constInfo (hs, id)` returns the declaration metadata of `id`. *)
  val constInfo : ho_sig * ho_sym_id -> ho_sym_info

  (* `consts hs` returns all declared higher-order constants in declaration order. *)
  val consts : ho_sig -> ho_sym_id list

  (* `compareSym (a, b)` defines a deterministic total order on `ho_sym_id`. *)
  val compareSym : ho_sym_id * ho_sym_id -> order

  (* `compareVar (a, b)` defines a deterministic total order on `ho_var`. *)
  val compareVar : ho_var * ho_var -> order

  (* `compareMeta (a, b)` defines a deterministic total order on `meta_var`. *)
  val compareMeta : meta_var * meta_var -> order

  (* `mkApp (head, args)` builds left-associated curried application `((head a1) ... an)`. *)
  val mkApp : t * t list -> t

  (* `stripApp tm` decomposes left-associated applications into `(head, args)`. *)
  val stripApp : t -> t * t list

  (* `mkLam (binders, body)` abstracts free variables `binders` into nested `Lam` nodes. *)
  val mkLam : ho_var list * t -> t

  (* `openTerm (body, replacement)` replaces dangling `Bound 0` in `body` with `replacement`. *)
  val openTerm : t * t -> t

  (* `closeTerm (v, body)` abstracts free variable `v` in `body` into `Bound 0`. *)
  val closeTerm : ho_var * t -> t

  (* `alphaEqual (a, b)` tests alpha-equivalence ignoring lambda binder display hints.

     Example: `let val (_, i) = Signature.addSort (Signature.empty, "i") in alphaEqual (Lam ("x", Base i, Bound 0), Lam ("y", Base i, Bound 0)) end` *)
  val alphaEqual : t * t -> bool

  (* `typeOf (hs, tm)` checks simple well-typedness and local closure of `tm` under `hs`.

     Raises: `Signature.LogicError` on type mismatch, dangling `Bound`, or depth/size overflow. *)
  val typeOf : ho_sig * t -> ty

  (* `freeVars tm` returns sorted distinct free variables of `tm`. *)
  val freeVars : t -> ho_var list

  (* `metaVars tm` returns sorted distinct metavariables of `tm`. *)
  val metaVars : t -> meta_var list

  (* `substFree (v, replacement, tm)` performs capture-avoiding substitution `[v := replacement] tm`. *)
  val substFree : ho_var * t * t -> t

  (* The empty metavariable substitution. *)
  val emptyMetaSubst : meta_subst

  (* `extendMetaSubst (sub, mv, tm)` adds `mv |-> tm` to `sub`. *)
  val extendMetaSubst : meta_subst * meta_var * t -> meta_subst

  (* `lookupMetaSubst (sub, mv)` looks up `mv` in `sub`. *)
  val lookupMetaSubst : meta_subst * meta_var -> t option

  (* `metaSubstToList sub` returns the canonical sorted binding list of `sub`. *)
  val metaSubstToList : meta_subst -> (meta_var * t) list

  (* `applyMetaSubst (sub, tm)` applies `sub` to all metavariables in `tm`. *)
  val applyMetaSubst : meta_subst * t -> t

  (* `composeMetaSubst (s2, s1)` computes `s2 o s1` over metavariables. *)
  val composeMetaSubst : meta_subst * meta_subst -> meta_subst

  (* `betaNormalize {maxSteps} tm` reduces beta-redexes to normal form within `maxSteps`.

     Raises: `Signature.LogicError` if `maxSteps` or node limits are exceeded. *)
  val betaNormalize : {maxSteps : int} -> t -> t

  (* `betaEtaNormalize {maxSteps} (hs, tm)` computes the long/short beta-eta normal form of `tm`.

     Raises: `Signature.LogicError` if `tm` is ill-typed or exceeds `maxSteps`. *)
  val betaEtaNormalize : {maxSteps : int} -> ho_sig * t -> t

  (* `fromFoTerm (hs, tm)` losslessly embeds a first-order `Term.t` into `HoTerm.t`. *)
  val fromFoTerm : ho_sig * Term.t -> t

  (* `toFoTerm (hs, tm)` projects a binder-free first-order `HoTerm.t` back to `Term.t option`. *)
  val toFoTerm : ho_sig * t -> Term.t option
end

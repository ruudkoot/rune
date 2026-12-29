(* Reduction and simplification orders over first-order terms: Lexicographic
   Path Order (LPO), Knuth-Bendix Order (KBO) with weight-admissibility
   checking, and Multiset Path Order (MPO).

   Area: Logic and solvers *)
signature TERM_ORDER =
sig
  (* Strict partial precedence ordering on function symbols (earlier symbol has higher precedence). *)
  type precedence = Signature.symbol_id list

  (* Knuth-Bendix Order weights: positive variable weight `w0` and non-negative symbol weights. *)
  type kbo_weights = {
    varWeight : int,
    symbolWeights : (Signature.symbol_id * int) list,
    defaultWeight : int
  }

  (* Simplification order selection. *)
  datatype order_spec =
      Lpo of precedence                          (* Lexicographic Path Order over `precedence`. *)
    | Kbo of {precedence : precedence, weights : kbo_weights} (* Knuth-Bendix Order with admissible weights. *)
    | Mpo of precedence                          (* Multiset Path Order over `precedence`. *)

  (* Result of comparing two terms under a partial reduction order. *)
  datatype order_rel =
      Greater      (* `s > t` strictly in the reduction order. *)
    | Less         (* `s < t` strictly in the reduction order. *)
    | Equal        (* `s` and `t` are structurally equal (`s = t`). *)
    | Incomparable (* Neither `s >= t` nor `t >= s` holds for all ground instances. *)

  (* Orientation outcome for an equational pair `(lhs, rhs)`. *)
  datatype orient_result =
      OrientLR    (* Strictly orientable as `lhs -> rhs` (`lhs > rhs`). *)
    | OrientRL    (* Strictly orientable as `rhs -> lhs` (`rhs > lhs`). *)
    | Unorientable (* Equal or incomparable under the chosen order. *)

  (* `defaultKbo sig0` builds an admissible unit-weight KBO using declaration order as precedence. *)
  val defaultKbo : Signature.t -> order_spec

  (* `defaultLpo sig0` builds an LPO using declaration order as precedence. *)
  val defaultLpo : Signature.t -> order_spec

  (* `validateOrder (sig0, ord)` verifies well-formedness and KBO weight admissibility.

     Raises: `Signature.LogicError` if `w0 <= 0`, any weight is negative, or a unary weight-0 symbol is not maximal. *)
  val validateOrder : Signature.t * order_spec -> unit

  (* `compare (sig0, ord, s, t)` compares `s` and `t` under `ord`.

     Example: `let val (s, i) = Signature.addSort (Signature.empty, "i") val (s, f) = Signature.addSymbol (s, {name = "f", argSorts = [i], resultSort = i, props = [], syntax = NONE}) val x = Term.Var (Term.mkVar ("x", i)) in compare (s, defaultKbo s, Term.App (f, [x]), x) = Greater end` *)
  val compare : Signature.t * order_spec * Term.t * Term.t -> order_rel

  (* `greater (sig0, ord, s, t)` returns `true` iff `s > t` strictly under `ord`. *)
  val greater : Signature.t * order_spec * Term.t * Term.t -> bool

  (* `orient (sig0, ord, (s, t))` checks whether `(s, t)` can be strictly oriented by `ord`. *)
  val orient : Signature.t * order_spec * Term.equation -> orient_result
end

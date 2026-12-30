(* Private local ordered maps, sets, and AC term helpers for `lib/logic`
   built over `lib/logic/rewrite`'s public `Signature` and `Term` structures
   (not exported). *)

structure LogicUtil =
struct
  structure SortMap = OrdMapFn (struct type ord_key = Signature.sort_id val compare = Signature.compareSort end)
  structure SortSet = OrdSetFn (struct type ord_key = Signature.sort_id val compare = Signature.compareSort end)
  structure SymMap = OrdMapFn (struct type ord_key = Signature.symbol_id val compare = Signature.compareSymbol end)
  structure SymSet = OrdSetFn (struct type ord_key = Signature.symbol_id val compare = Signature.compareSymbol end)
  structure VarMap = OrdMapFn (struct type ord_key = Term.var val compare = Term.compareVar end)
  structure VarSet = OrdSetFn (struct type ord_key = Term.var val compare = Term.compareVar end)
  structure TermMap = OrdMapFn (struct type ord_key = Term.t val compare = Term.compare end)

  fun eqVar (a : Term.var, b : Term.var) : bool =
    Term.compareVar (a, b) = EQUAL

  fun compareTermPair ((a1, b1) : Term.t * Term.t, (a2, b2) : Term.t * Term.t) : order =
    case Term.compare (a1, a2) of
      EQUAL => Term.compare (b1, b2)
    | ord => ord

  fun compareTermList ([] : Term.t list, [] : Term.t list) : order = EQUAL
    | compareTermList ([], _ :: _) = LESS
    | compareTermList (_ :: _, []) = GREATER
    | compareTermList (x :: xs, y :: ys) =
        (case Term.compare (x, y) of
           EQUAL => compareTermList (xs, ys)
         | ord => ord)

  structure TermPairMap = OrdMapFn (
    struct
      type ord_key = Term.t * Term.t
      val compare = compareTermPair
    end)

  fun flattenAc (acSym : Signature.symbol_id, tm : Term.t, acc : Term.t list) : Term.t list =
    case tm of
      Term.App (f, [a, b]) =>
        if f = acSym then flattenAc (acSym, a, flattenAc (acSym, b, acc))
        else tm :: acc
    | _ => tm :: acc

  fun multisetSubtractSorted (superList : Term.t list, subList : Term.t list) : Term.t list option =
    let
      fun go (xs, [], revRem) = SOME (List.revAppend (revRem, xs))
        | go ([], _ :: _, _) = NONE
        | go (x :: xs, y :: ys, revRem) =
            (case Term.compare (x, y) of
               EQUAL => go (xs, ys, revRem)
             | LESS => go (xs, y :: ys, x :: revRem)
             | GREATER => NONE)
    in
      go (superList, subList, [])
    end
end

(* Internal ordered map and set instantiations shared across lib/logic. *)
structure LogicMaps =
struct
  structure SortMap = OrdMapFn (struct type ord_key = Signature.sort_id val compare = Signature.compareSort end)
  structure SortSet = OrdSetFn (struct type ord_key = Signature.sort_id val compare = Signature.compareSort end)
  structure SymMap = OrdMapFn (struct type ord_key = Signature.symbol_id val compare = Signature.compareSymbol end)
  structure SymSet = OrdSetFn (struct type ord_key = Signature.symbol_id val compare = Signature.compareSymbol end)
  structure VarMap = OrdMapFn (struct type ord_key = Term.var val compare = Term.compareVar end)
  structure VarSet = OrdSetFn (struct type ord_key = Term.var val compare = Term.compareVar end)
  structure TermMap = OrdMapFn (struct type ord_key = Term.t val compare = Term.compare end)
  structure TermSet = OrdSetFn (struct type ord_key = Term.t val compare = Term.compare end)
end

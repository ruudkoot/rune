(* SpecPreludeScript.sml -- the HOL4 prelude of the runespec export (docs/plans/specification.md, D8, M9), written
   by hand and copied into spec/generated/hol by `runespec --hol`.
   Finite sets as lists sorted by their elements' order (4.2 Fin A, equal up to order and repetition: the sorted
   list is the canonical form, which is what the engine prints, so that the replay's EVAL and the derivation
   agree syntactically), finite maps as association lists sorted by key (A -fin-> B, one entry per key; a
   modification f + g inserts g's entries into f), atoms as numbers (D2: TyName, ExName and Addr are atoms with
   a stamp; a type name carries its attributes beside the stamp, SpecObjScript).
   The orders: str_lt is the byte order of strings (the engine's String.compare); lab_lt orders record labels
   as the engine does (alphabetic labels before numeric ones, numeric ones by value); numbers by <; type names
   by stamp (SpecObjScript's insertSetT, plusMapT).  The predicates (MEM, subsetSet) are booleans, as HOL4 has
   them; memb is MEM under the name the other preludes give the boolean membership.
   Check: Holmake in a copy of spec/generated/hol (HOL4 Trindemossen 2). *)
open HolKernel Parse boolLib bossLib;
open listTheory optionTheory pairTheory stringTheory;

val _ = new_theory "SpecPrelude";

Type atom = ``:num``;

(* ---- orders ---- *)
Definition str_lt_def:
  (str_lt [] [] = F) /\
  (str_lt [] (d :: t) = T) /\
  (str_lt (c :: s) [] = F) /\
  (str_lt (c :: s) (d :: t) = (if ORD c < ORD d then T else if ORD c = ORD d then str_lt s t else F))
End
Definition is_num_lab_def:
  is_num_lab s <=> s <> "" /\ EVERY isDigit s
End
Definition num_of_lab_def:
  num_of_lab s = FOLDL (\acc c. 10 * acc + (ORD c - 48)) 0 s
End
Definition lab_lt_def:
  lab_lt a b = if is_num_lab a then (is_num_lab b /\ num_of_lab a < num_of_lab b)
               else if is_num_lab b then T else str_lt a b
End

(* ---- sets as sorted lists ---- *)
Definition memb_def:
  memb x s <=> MEM x s
End
Definition insertSetBy_def:
  (insertSetBy lt x [] = [x]) /\
  (insertSetBy lt x (y :: s) = if x = y then y :: s else if lt x y then x :: y :: s else y :: insertSetBy lt x s)
End
Definition unionSetBy_def:
  unionSetBy lt s t = FOLDL (\acc x. insertSetBy lt x acc) t s
End
Definition setOfListBy_def:
  setOfListBy lt xs = FOLDL (\acc x. insertSetBy lt x acc) [] xs
End
Definition insertSet_def:
  insertSet x s = insertSetBy str_lt x s
End
Definition unionSet_def:
  unionSet s t = unionSetBy str_lt s t
End
Definition setOfList_def:
  setOfList xs = setOfListBy str_lt xs
End
Definition insertSetN_def:
  insertSetN x s = insertSetBy (\a b. a < b) x s
End
Definition unionSetN_def:
  unionSetN s t = unionSetBy (\a b. a < b) s t
End
Definition interSet_def:
  interSet s t = FILTER (\x. MEM x t) s
End
Definition diffSet_def:
  diffSet s t = FILTER (\x. ~MEM x t) s
End
Definition subsetSet_def:
  subsetSet s t <=> EVERY (\x. MEM x t) s
End
Definition subsets_def:
  (subsets [] = [[]]) /\
  (subsets (x :: xs) = let ss = subsets xs in ss ++ MAP (\s. x :: s) ss)
End

(* ---- finite maps as sorted association lists (4.2) ---- *)
Definition lookupMap_def:
  (lookupMap [] k = NONE) /\
  (lookupMap ((k', v) :: rest) k = (if k = k' then SOME v else lookupMap rest k))
End
Definition Dom_def:
  Dom m = MAP FST m
End
Definition Ran_def:
  Ran m = MAP SND m
End
Definition insertMapBy_def:
  (insertMapBy lt k v [] = [(k, v)]) /\
  (insertMapBy lt k v ((k', v') :: rest) =
     if k = k' then (k, v) :: rest else if lt k k' then (k, v) :: (k', v') :: rest else (k', v') :: insertMapBy lt k v rest)
End
(* f + g, f modified by g: Dom (f + g) = Dom f union Dom g, (f + g)(a) = g(a) if a in Dom g, f(a) otherwise *)
Definition plusMapBy_def:
  plusMapBy lt f g = FOLDL (\acc (k, v). insertMapBy lt k v acc) f g
End
Definition plusMap_def:
  plusMap f g = plusMapBy str_lt f g
End
Definition plusMapL_def:
  plusMapL f g = plusMapBy lab_lt f g
End
Definition plusMapN_def:
  plusMapN f g = plusMapBy (\a b. a < b) f g
End

(* ---- strings and the fresh type variables of 4.4's eta-conversion ---- *)
Definition take2_def:
  take2 s = TAKE 2 s
End
Definition strcat_def:
  strcat a b = STRCAT a b
End
Definition fresh_tyvars_def:
  fresh_tyvars n = GENLIST (\i. STRCAT "'" (REPLICATE (i + 1) #"x")) n
End

val _ = export_theory();

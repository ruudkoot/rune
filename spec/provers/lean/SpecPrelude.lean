/- SpecPrelude.lean -- the Lean 4 prelude of the runespec export (docs/plans/specification.md, D8, M9), written
   by hand and copied into spec/generated/lean by `runespec --lean`: what spec/provers/hol/SpecPreludeScript.sml
   gives the HOL4 backend, with the same names.
   Finite sets as lists sorted by their elements' order (4.2 Fin A, equal up to order and repetition; the sorted
   list is the canonical form the engine prints), finite maps as association lists sorted by key (A -fin-> B, one
   entry per key; f + g inserts g's entries into f), atoms as numbers (D2: TyName, ExName and Addr are atoms with
   a stamp), the option type (Option, some/none) and tuples (Prod) as Lean's own.
   The functions compute (they need a DecidableEq on the elements, which the export derives for the datatypes it
   compares); the predicates (memSet, subsetSet, notin) are Props, so a rule's side condition reads as the book
   writes it; memb is the boolean membership the functions use.  The orders: str_lt is the order of strings by
   code points (the byte order of the engine on ASCII), lab_lt the engine's order of record labels (alphabetic
   before numeric, numeric by value), < on numbers.  Only Init is imported: no Std, no Mathlib.
   Check: ulimit -v 3000000; nice -n 19 timeout 600 lean -j1 -s 1024 SpecPrelude.lean   (Lean 4.34.1) -/
set_option autoImplicit false

abbrev atom : Type := Nat

/-! ## orders -/
def str_lt (a b : String) : Bool := decide (a < b)
def is_num_lab (s : String) : Bool := s != "" && s.toList.all Char.isDigit
def num_of_lab (s : String) : Nat := s.toList.foldl (fun acc c => 10 * acc + (c.toNat - 48)) 0
def lab_lt (a b : String) : Bool :=
  if is_num_lab a then is_num_lab b && decide (num_of_lab a < num_of_lab b)
  else if is_num_lab b then true else str_lt a b

/-! ## sets as sorted lists -/
def memSet {α : Type} (x : α) (s : List α) : Prop := x ∈ s           -- x in s;  HOL4: MEM
def notin {α : Type} (x : α) (s : List α) : Prop := x ∉ s            -- x notin s: the fresh premise of D2
def memb {α : Type} [DecidableEq α] (x : α) (s : List α) : Bool := s.any (fun y => decide (y = x))
def insertSetBy {α : Type} [DecidableEq α] (lt : α → α → Bool) (x : α) : List α → List α
  | [] => [x]
  | y :: s' => if x = y then y :: s' else if lt x y then x :: y :: s' else y :: insertSetBy lt x s'
def unionSetBy {α : Type} [DecidableEq α] (lt : α → α → Bool) (s t : List α) : List α := s.foldl (fun acc x => insertSetBy lt x acc) t
def setOfListBy {α : Type} [DecidableEq α] (lt : α → α → Bool) (xs : List α) : List α := xs.foldl (fun acc x => insertSetBy lt x acc) []
def insertSet (x : String) (s : List String) : List String := insertSetBy str_lt x s
def unionSet (s t : List String) : List String := unionSetBy str_lt s t
def setOfList (xs : List String) : List String := setOfListBy str_lt xs
def insertSetN (x : Nat) (s : List Nat) : List Nat := insertSetBy (fun a b => decide (a < b)) x s
def unionSetN (s t : List Nat) : List Nat := unionSetBy (fun a b => decide (a < b)) s t
def interSet {α : Type} [DecidableEq α] (s t : List α) : List α := s.filter (fun x => memb x t)
def diffSet {α : Type} [DecidableEq α] (s t : List α) : List α := s.filter (fun x => !memb x t)
def subsetSet {α : Type} (s t : List α) : Prop := ∀ x, x ∈ s → x ∈ t   -- HOL4: EVERY (\x. MEM x t) s
def emptySet {α : Type} : List α := []
def subsets {α : Type} : List α → List (List α)
  | [] => [[]]
  | x :: xs => let ss := subsets xs; ss ++ ss.map (fun s => x :: s)

/-! ## finite maps as sorted association lists (4.2) -/
def lookupMap {κ ν : Type} [DecidableEq κ] : List (κ × ν) → κ → Option ν
  | [], _ => none
  | (k', v) :: rest, k => if k = k' then some v else lookupMap rest k
def Dom {κ ν : Type} (m : List (κ × ν)) : List κ := m.map Prod.fst
def Ran {κ ν : Type} (m : List (κ × ν)) : List ν := m.map Prod.snd
def emptyMap {κ ν : Type} : List (κ × ν) := []
def singletonMap {κ ν : Type} (k : κ) (v : ν) : List (κ × ν) := [(k, v)]   -- {k |-> v}
def insertMapBy {κ ν : Type} [DecidableEq κ] (lt : κ → κ → Bool) (k : κ) (v : ν) : List (κ × ν) → List (κ × ν)
  | [] => [(k, v)]
  | (k', v') :: rest => if k = k' then (k, v) :: rest else if lt k k' then (k, v) :: (k', v') :: rest else (k', v') :: insertMapBy lt k v rest
/-- f + g, f modified by g: Dom (f + g) = Dom f union Dom g, (f + g)(a) = g(a) if a in Dom g, f(a) otherwise -/
def plusMapBy {κ ν : Type} [DecidableEq κ] (lt : κ → κ → Bool) (f g : List (κ × ν)) : List (κ × ν) :=
  g.foldl (fun acc kv => insertMapBy lt kv.1 kv.2 acc) f
def plusMap {ν : Type} (f g : List (String × ν)) : List (String × ν) := plusMapBy str_lt f g
def plusMapL {ν : Type} (f g : List (String × ν)) : List (String × ν) := plusMapBy lab_lt f g
def plusMapN {ν : Type} (f g : List (Nat × ν)) : List (Nat × ν) := plusMapBy (fun a b => decide (a < b)) f g
def inDom {κ ν : Type} (k : κ) (m : List (κ × ν)) : Prop := k ∈ Dom m

/-! ## strings and the fresh type variables of 4.4's eta-conversion -/
def take2 (s : String) : String := String.ofList (s.toList.take 2)
def strcat (a b : String) : String := a ++ b
def fresh_tyvars (n : Nat) : List String := (List.range n).map (fun i => "'" ++ String.ofList (List.replicate (i + 1) 'x'))

/-! ## the shape of the sanity lemmas the backend may emit; the proofs are not part of the export -/
theorem lookupMap_cons_same {κ ν : Type} [DecidableEq κ] (rest : List (κ × ν)) (k : κ) (v : ν) :
    lookupMap ((k, v) :: rest) k = some v := by
  simp [lookupMap]

#check @lookupMap
#check @plusMap

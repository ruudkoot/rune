/- SpecPrelude.lean -- the Lean 4 prelude of the runespec export (docs/plans/specification.md, D8, M9), written
   by hand: what spec/generated/hol/SpecPreludeScript.sml gives the HOL4 backend, with the same names.
   Finite sets as lists (4.2 Fin A, equal up to order and repetition), finite maps as association lists
   (A -fin-> B, the first entry of a key wins), atoms as numbers (D2: TyName, ExName and Addr are atoms with a
   stamp), the option type (Option, some/none) and tuples (Prod) as Lean's own.
   The functions compute (they need a DecidableEq on the elements, which `deriving DecidableEq` gives every
   object datatype); the predicates (memSet, subsetSet, notin) are Props, so a rule's side condition reads as
   the book writes it.  Only Init is imported: no Std, no Mathlib.
   Check: ulimit -v 3000000; nice -n 19 timeout 600 lean SpecPrelude.lean   (Lean 4.34.1) -/
set_option autoImplicit false

abbrev atom : Type := Nat

/-! ## sets as lists -/
def memSet {α : Type} (x : α) (s : List α) : Prop := x ∈ s           -- x in s;  HOL4: MEM
def notin {α : Type} (x : α) (s : List α) : Prop := x ∉ s            -- x notin s: the fresh premise of D2
def memb {α : Type} [DecidableEq α] (x : α) (s : List α) : Bool := s.any (fun y => decide (y = x))
def insertSet {α : Type} [DecidableEq α] (x : α) (s : List α) : List α := if memb x s then s else x :: s
def unionSet {α : Type} [DecidableEq α] (s t : List α) : List α := s.foldl (fun acc x => insertSet x acc) t
def interSet {α : Type} [DecidableEq α] (s t : List α) : List α := s.filter (fun x => memb x t)
def diffSet {α : Type} [DecidableEq α] (s t : List α) : List α := s.filter (fun x => !memb x t)
def subsetSet {α : Type} (s t : List α) : Prop := ∀ x, x ∈ s → x ∈ t   -- HOL4: EVERY (\x. MEM x t) s
def setOfList {α : Type} [DecidableEq α] (xs : List α) : List α := xs.foldl (fun acc x => insertSet x acc) []
def emptySet {α : Type} : List α := []

/-! ## finite maps as association lists (4.2) -/
def lookupMap {κ ν : Type} [DecidableEq κ] : List (κ × ν) → κ → Option ν
  | [], _ => none
  | (k', v) :: rest, k => if k = k' then some v else lookupMap rest k
def Dom {κ ν : Type} (m : List (κ × ν)) : List κ := m.map Prod.fst
def Ran {κ ν : Type} (m : List (κ × ν)) : List ν := m.map Prod.snd
def emptyMap {κ ν : Type} : List (κ × ν) := []
def singletonMap {κ ν : Type} (k : κ) (v : ν) : List (κ × ν) := [(k, v)]   -- {k |-> v}
/-- f + g, f modified by g: Dom (f + g) = Dom f union Dom g, (f + g)(a) = g(a) if a in Dom g, f(a) otherwise -/
def plusMap {κ ν : Type} [DecidableEq κ] (f g : List (κ × ν)) : List (κ × ν) :=
  g ++ f.filter (fun kv => !memb kv.1 (g.map Prod.fst))
def inDom {κ ν : Type} (k : κ) (m : List (κ × ν)) : Prop := k ∈ Dom m

/-! ## the shape of the sanity lemmas the backend may emit; the proofs are not part of the export -/
theorem lookupMap_app_left {κ ν : Type} [DecidableEq κ] (g h : List (κ × ν)) (k : κ) (v : ν)
    (hg : lookupMap g k = some v) : lookupMap (g ++ h) k = some v := by
  induction g with
  | nil => simp [lookupMap] at hg
  | cons kv rest ih =>
    obtain ⟨k', v'⟩ := kv
    simp only [List.cons_append, lookupMap] at hg ⊢
    by_cases hk : k = k'
    · simp [hk] at hg ⊢; exact hg
    · simp [hk] at hg ⊢; exact ih hg
theorem lookupMap_plusMap_left {κ ν : Type} [DecidableEq κ] (f g : List (κ × ν)) (k : κ) (v : ν)
    (h : lookupMap g k = some v) : lookupMap (plusMap f g) k = some v :=
  lookupMap_app_left g _ k v h

#check @lookupMap
#check @plusMap

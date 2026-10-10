(* SpecPrelude.v -- the Rocq prelude of the runespec export (docs/plans/specification.md, D8, M9), written by hand:
   what spec/generated/hol/SpecPreludeScript.sml gives the HOL4 backend, with the same names.
   Finite sets as lists (4.2 Fin A, equal up to order and repetition), finite maps as association lists
   (A -fin-> B, the first entry of a key wins), atoms as numbers (D2: TyName, ExName and Addr are atoms with a
   stamp), the option type and tuples as Rocq's own.
   The functions compute (they need a decidable equality on the elements: the class EqDec below, with the
   instances the export's keys and elements need); the predicates (memSet, subsetSet, notin) are Props, so a
   rule's side condition reads as the book writes it, with no `= true`.
   Check: ulimit -v 3000000; nice -n 19 timeout 600 coqc -Q . Spec SpecPrelude.v   (Rocq 9.3.0 with rocq-stdlib) *)
From Stdlib Require Import List Bool String PeanoNat.
Import ListNotations.
Open Scope string_scope.

Definition atom : Type := nat.

(* ---- decidable equality on the keys and elements the export uses ---- *)
Class EqDec (A : Type) := eq_dec : forall x y : A, {x = y} + {x <> y}.
#[export] Instance EqDec_nat : EqDec nat := Nat.eq_dec.
#[export] Instance EqDec_bool : EqDec bool := Bool.bool_dec.
#[export] Instance EqDec_string : EqDec string := String.string_dec.
#[export] Instance EqDec_prod {A B} `{EqDec A} `{EqDec B} : EqDec (A * B).
Proof. intros [a b] [a' b']; destruct (eq_dec a a'), (eq_dec b b'); subst; auto; right; congruence. Defined.
#[export] Instance EqDec_list {A} `{EqDec A} : EqDec (list A) := list_eq_dec eq_dec.
#[export] Instance EqDec_option {A} `{EqDec A} : EqDec (option A).
Proof. intros [a|] [a'|]; try (right; congruence); try (left; reflexivity); destruct (eq_dec a a'); subst; auto; right; congruence. Defined.
Definition eqb {A} `{EqDec A} (x y : A) : bool := if eq_dec x y then true else false.

(* ---- sets as lists ---- *)
Definition memSet {A} (x : A) (s : list A) : Prop := In x s.               (* x in s;  HOL4: MEM *)
Definition notin {A} (x : A) (s : list A) : Prop := ~ In x s.              (* x notin s: the fresh premise of D2 *)
Definition memb {A} `{EqDec A} (x : A) (s : list A) : bool := existsb (eqb x) s.   (* the boolean membership the functions use *)
Definition insertSet {A} `{EqDec A} (x : A) (s : list A) : list A := if memb x s then s else x :: s.
Definition unionSet {A} `{EqDec A} (s t : list A) : list A := fold_left (fun acc x => insertSet x acc) s t.
Definition interSet {A} `{EqDec A} (s t : list A) : list A := filter (fun x => memb x t) s.
Definition diffSet {A} `{EqDec A} (s t : list A) : list A := filter (fun x => negb (memb x t)) s.
Definition subsetSet {A} (s t : list A) : Prop := incl s t.               (* HOL4: EVERY (\x. MEM x t) s *)
Definition setOfList {A} `{EqDec A} (xs : list A) : list A := fold_left (fun acc x => insertSet x acc) xs [].
Definition emptySet {A} : list A := [].

(* ---- finite maps as association lists (4.2) ---- *)
Fixpoint lookupMap {K V} `{EqDec K} (m : list (K * V)) (k : K) : option V :=
  match m with
  | [] => None
  | (k', v) :: rest => if eq_dec k k' then Some v else lookupMap rest k
  end.
Definition Dom {K V} (m : list (K * V)) : list K := map fst m.
Definition Ran {K V} (m : list (K * V)) : list V := map snd m.
Definition emptyMap {K V} : list (K * V) := [].
Definition singletonMap {K V} (k : K) (v : V) : list (K * V) := [(k, v)].   (* {k |-> v} *)
(* f + g, f modified by g: Dom (f + g) = Dom f union Dom g, (f + g)(a) = g(a) if a in Dom g, f(a) otherwise *)
Definition plusMap {K V} `{EqDec K} (f g : list (K * V)) : list (K * V) :=
  g ++ filter (fun kv => negb (memb (fst kv) (map fst g))) f.
Definition inDom {K V} (k : K) (m : list (K * V)) : Prop := In k (Dom m).

(* ---- the shape of the sanity lemmas the backend may emit; the proofs are not part of the export ---- *)
Lemma lookupMap_app_left {K V} `{EqDec K} (g h : list (K * V)) k v :
  lookupMap g k = Some v -> lookupMap (g ++ h) k = Some v.
Proof. induction g as [|[k' v'] g IH]; simpl; [discriminate|]. destruct (eq_dec k k'); auto. Qed.
Lemma lookupMap_plusMap_left {K V} `{EqDec K} (f g : list (K * V)) k v :
  lookupMap g k = Some v -> lookupMap (plusMap f g) k = Some v.
Proof. apply lookupMap_app_left. Qed.

(* SpecPrelude.v -- the Rocq prelude of the runespec export (docs/plans/specification.md, D8, M9), written by hand
   and copied into spec/generated/rocq by `runespec --rocq`: what spec/provers/hol/SpecPreludeScript.sml gives the
   HOL4 backend, with the same names.
   Finite sets as lists sorted by their elements' order (4.2 Fin A, equal up to order and repetition; the sorted
   list is the canonical form the engine prints), finite maps as association lists sorted by key (A -fin-> B, one
   entry per key; f + g inserts g's entries into f), atoms as numbers (D2: TyName, ExName and Addr are atoms with
   a stamp), the option type and tuples as Rocq's own.
   The functions compute (they need a decidable equality on the elements: the class EqDec below, with the
   instances the export's keys and elements need); the predicates (memSet, subsetSet, notin) are Props, so a
   rule's side condition reads as the book writes it, with no `= true`; memb is the boolean membership the
   functions use.  The orders: str_lt is the byte order of strings, lab_lt the engine's order of record labels
   (alphabetic before numeric, numeric by value), Nat.ltb for numbers.
   Check: ulimit -v 3000000; nice -n 19 timeout 600 coqc -Q . Spec SpecPrelude.v   (Rocq 9.3.0 with rocq-stdlib) *)
From Stdlib Require Import List Bool String Ascii PeanoNat.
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

(* ---- orders ---- *)
Fixpoint str_lt (a b : string) : bool :=
  match a, b with
  | EmptyString, EmptyString => false
  | EmptyString, String _ _ => true
  | String _ _, EmptyString => false
  | String c s, String d t => if Nat.ltb (nat_of_ascii c) (nat_of_ascii d) then true
                              else if Nat.eqb (nat_of_ascii c) (nat_of_ascii d) then str_lt s t else false
  end.
Definition is_digit (c : ascii) : bool := Nat.leb 48 (nat_of_ascii c) && Nat.leb (nat_of_ascii c) 57.
Definition is_num_lab (s : string) : bool := negb (eqb s "") && forallb is_digit (list_ascii_of_string s).
Definition num_of_lab (s : string) : nat := fold_left (fun acc c => 10 * acc + (nat_of_ascii c - 48)) (list_ascii_of_string s) 0.
Definition lab_lt (a b : string) : bool :=
  if is_num_lab a then is_num_lab b && Nat.ltb (num_of_lab a) (num_of_lab b)
  else if is_num_lab b then true else str_lt a b.

(* ---- sets as sorted lists ---- *)
Definition memSet {A} (x : A) (s : list A) : Prop := In x s.               (* x in s;  HOL4: MEM *)
Definition notin {A} (x : A) (s : list A) : Prop := ~ In x s.              (* x notin s: the fresh premise of D2 *)
Definition memb {A} `{EqDec A} (x : A) (s : list A) : bool := existsb (eqb x) s.   (* the boolean membership the functions use *)
Fixpoint insertSetBy {A} `{EqDec A} (lt : A -> A -> bool) (x : A) (s : list A) : list A :=
  match s with
  | [] => [x]
  | y :: s' => if eqb x y then y :: s' else if lt x y then x :: y :: s' else y :: insertSetBy lt x s'
  end.
Definition unionSetBy {A} `{EqDec A} (lt : A -> A -> bool) (s t : list A) : list A := fold_left (fun acc x => insertSetBy lt x acc) s t.
Definition setOfListBy {A} `{EqDec A} (lt : A -> A -> bool) (xs : list A) : list A := fold_left (fun acc x => insertSetBy lt x acc) xs [].
Definition insertSet (x : string) (s : list string) : list string := insertSetBy str_lt x s.
Definition unionSet (s t : list string) : list string := unionSetBy str_lt s t.
Definition setOfList (xs : list string) : list string := setOfListBy str_lt xs.
Definition insertSetN (x : nat) (s : list nat) : list nat := insertSetBy Nat.ltb x s.
Definition unionSetN (s t : list nat) : list nat := unionSetBy Nat.ltb s t.
Definition interSet {A} `{EqDec A} (s t : list A) : list A := filter (fun x => memb x t) s.
Definition diffSet {A} `{EqDec A} (s t : list A) : list A := filter (fun x => negb (memb x t)) s.
Definition subsetSet {A} (s t : list A) : Prop := incl s t.               (* HOL4: EVERY (\x. MEM x t) s *)
Definition emptySet {A} : list A := [].
Fixpoint subsets {A} (xs : list A) : list (list A) :=
  match xs with
  | [] => [[]]
  | x :: xs' => let ss := subsets xs' in ss ++ map (fun s => x :: s) ss
  end.

(* ---- finite maps as sorted association lists (4.2) ---- *)
Fixpoint lookupMap {K V} `{EqDec K} (m : list (K * V)) (k : K) : option V :=
  match m with
  | [] => None
  | (k', v) :: rest => if eq_dec k k' then Some v else lookupMap rest k
  end.
Definition Dom {K V} (m : list (K * V)) : list K := map fst m.
Definition Ran {K V} (m : list (K * V)) : list V := map snd m.
Definition emptyMap {K V} : list (K * V) := [].
Definition singletonMap {K V} (k : K) (v : V) : list (K * V) := [(k, v)].   (* {k |-> v} *)
Fixpoint insertMapBy {K V} `{EqDec K} (lt : K -> K -> bool) (k : K) (v : V) (m : list (K * V)) : list (K * V) :=
  match m with
  | [] => [(k, v)]
  | (k', v') :: rest => if eqb k k' then (k, v) :: rest else if lt k k' then (k, v) :: (k', v') :: rest else (k', v') :: insertMapBy lt k v rest
  end.
(* f + g, f modified by g: Dom (f + g) = Dom f union Dom g, (f + g)(a) = g(a) if a in Dom g, f(a) otherwise *)
Definition plusMapBy {K V} `{EqDec K} (lt : K -> K -> bool) (f g : list (K * V)) : list (K * V) :=
  fold_left (fun acc kv => insertMapBy lt (fst kv) (snd kv) acc) g f.
Definition plusMap {V} (f g : list (string * V)) : list (string * V) := plusMapBy str_lt f g.
Definition plusMapL {V} (f g : list (string * V)) : list (string * V) := plusMapBy lab_lt f g.
Definition plusMapN {V} (f g : list (nat * V)) : list (nat * V) := plusMapBy Nat.ltb f g.
Definition inDom {K V} (k : K) (m : list (K * V)) : Prop := In k (Dom m).

(* ---- strings and the fresh type variables of 4.4's eta-conversion ---- *)
Definition take2 (s : string) : string := substring 0 2 s.
Definition strcat (a b : string) : string := String.append a b.
Fixpoint xs_of (n : nat) : string := match n with O => EmptyString | S n' => String "x"%char (xs_of n') end.
Definition fresh_tyvars (n : nat) : list string := map (fun i => String.append "'" (xs_of (i + 1))) (seq 0 n).

(* ---- the shape of the sanity lemmas the backend may emit; the proofs are not part of the export ---- *)
Lemma lookupMap_insert_same {K V} `{EqDec K} (lt : K -> K -> bool) (m : list (K * V)) k v :
  lookupMap (insertMapBy lt k v m) k = Some v.
Proof.
  induction m as [|[k' v'] m IH]; simpl.
  - destruct (eq_dec k k); congruence.
  - unfold eqb. destruct (eq_dec k k') as [e|e]; simpl.
    + destruct (eq_dec k k); congruence.
    + destruct (lt k k'); simpl.
      * destruct (eq_dec k k); congruence.
      * destruct (eq_dec k k'); [congruence | exact IH].
Qed.

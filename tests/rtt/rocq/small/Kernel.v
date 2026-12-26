(* One of each thing that a .vo may declare, for the tests of the reader. It is
   compiled without the prelude; README.md beside it says how. *)

Set Warnings "-register-all".
Declare ML Module "rocq-runtime.plugins.ltac".
Set Default Proof Mode "Classic".
Notation "A -> B" := (forall _ : A, B) (at level 99, right associativity, B at level 200).

(* ---- Inductive types ---- *)

Inductive nat : Set := O | S (n : nat).
Inductive vector (A : Type) : nat -> Type :=
| nil : vector A O
| cons (n : nat) (a : A) (m := S n) : vector A n -> vector A m.
Arguments cons {A} n a _.
Inductive tree (A : Type) := node (a : A) (f : forest A)
with forest (A : Type) := leaf | grove (t : tree A) (f : forest A).
Inductive list (A : Type) := done | more (a : A) (l : list A).
Inductive rose := Rose (l : list rose).
CoInductive stream (A : Type) := next (a : A) (s : stream A).
Inductive empty : Prop := .
Inductive equal (A : Type) (a : A) : A -> Prop := same : equal A a a.
Arguments same {A} a.
Inductive squash (A : Type) : SProp := squashed (a : A).

Record both (A B : Type) := Both {left : A; right : B; first := left}.
Set Primitive Projections.
Record point := Point {x : nat; y : nat; sum := x; z : nat}.
Record boxed (A : SProp) : SProp := Boxed {unboxed : A}.
Unset Primitive Projections.

(* ---- Terms ---- *)

Fixpoint add (n m : nat) {struct n} : nat := match n with O => m | S n => S (add n m) end.
Fixpoint size (A : Type) (t : tree A) {struct t} : nat :=
  match t with node _ _ f => S (sizes A f) end
with sizes (A : Type) (f : forest A) {struct f} : nat :=
  match f with leaf _ => O | grove _ t f => add (size A t) (sizes A f) end.
CoFixpoint always (A : Type) (a : A) : stream A := next A a (always A a).
Definition head (A : Type) (n : nat) (v : vector A (S n)) : A :=
  match v in vector _ k return match k with O => nat | S _ => A end with
  | nil _ => O
  | cons _ a _ => a
  end.
Definition across (p : point) : nat := p.(x).
Definition cast := (O <: nat).
Definition late := let n := S O in fun p : point => add n (z p).
Axiom choice : forall A : Prop, equal Prop A A.
Lemma right_unit : forall n : nat, equal nat (add n O) n.
Proof. exact (fix go n := match n return equal nat (add n O) n with
  | O => same O
  | S n => match go n in equal _ _ k return equal nat (S (add n O)) (S k) with same _ => same (S (add n O)) end
  end). Qed.

(* ---- Universes and sorts ---- *)

Set Universe Polymorphism.
Definition id@{u} (A : Type@{u}) (a : A) : A := a.
Lemma lifted@{u v | u < v} : Type@{u} -> Type@{v}.
Proof. exact (fun A => A). Qed.
Set Polymorphic Inductive Cumulativity.
Inductive pair@{u v} (A : Type@{u}) (B : Type@{v}) : Type@{max(u, v)} := both_of (a : A) (b : B).
Inductive wrap@{s; u} (A : Type@{s; u}) : Type@{s; u} := wrapped (a : A).
Inductive packed@{u +} := pack (A : Type@{u}).
Inductive used@{u +} := use (f : Type@{u} -> nat).
Definition nested@{u v | u < v, Set < u} : Type@{v} := pair@{v u} Type@{u} nat.
Unset Polymorphic Inductive Cumulativity.
Unset Universe Polymorphism.
Definition higher : Type := id Type (Type -> Type).

(* ---- A section with proofs ---- *)

Section Outer.
  Context (A : Type) (a : A).
  Let twice := S (S O).
  Variable h : equal A a a.
  Section Inner.
    Variable n : nat.
    Lemma kept : forall m : nat, equal nat (add n m) (add n m).
    Proof using n. exact (fun m => same (add n m)). Qed.
    Lemma with_both : equal A a a.
    Proof using h n. exact (match kept twice with same _ => h end). Qed.
  End Inner.
  Inductive under : nat -> Type := below : A -> under twice.
  Definition uses := with_both twice.
End Outer.
Set Universe Polymorphism.
Section Many.
  Universe u.
  Context (A : Type@{u}) (a : A).
  Lemma chosen@{v} : Type@{v} -> A.
  Proof using a. exact (fun _ => a). Qed.
  Definition again := chosen nat.
End Many.
Unset Universe Polymorphism.

(* ---- Modules ---- *)

Module Type Monoid.
  Parameter t : Type.
  Parameter zero : t.
  Parameter Inline(3) plus : t -> t -> t.
  Axiom unit : forall a : t, equal t (plus a zero) a.
  Definition double a := plus a a.
End Monoid.
Module Nat <: Monoid.
  Definition t := nat.
  Definition zero := O.
  Definition plus := add.
  Definition unit := right_unit.
  Definition double a := plus a a.
End Nat.
Module Theory (M : Monoid).
  Inductive holds : M.t -> Prop := any (a : M.t) : holds (M.plus a M.zero).
  Lemma all : forall a, holds a.
  Proof. exact (fun a => match M.unit a in equal _ _ b return holds b with same _ => any a end). Qed.
  Module Deep.
    Definition four := M.double (M.double M.zero).
    Lemma again : forall a, holds a.
    Proof. exact all. Qed.
  End Deep.
End Theory.
Module OfNat := Theory Nat.
Module Renamed := Nat.
Module Sealed : Monoid with Definition t := nat := Nat.
Module Type Two. Declare Module A : Monoid. Declare Module B : Monoid with Definition t := A.t. End Two.
Module Type Same (M : Monoid) := Two with Module A := M.
Module Grown. Include Nat. Include Theory Nat. Definition more := OfNat.all zero. End Grown.

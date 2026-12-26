(* What the kernel computes with, and what a library makes of another's modules,
   for the tests of the reader. README.md beside it says how it is compiled. *)
Require Import Small.Kernel.
Declare ML Module "rocq-runtime.plugins.number_string_notation".
Set Default Proof Mode "Classic".

(* ---- Numbers, strings and arrays of the machine ---- *)

Variant comparison := Eq | Lt | Gt.
Register comparison as kernel.ind_cmp.
Variant bool := true | false.
Register bool as kernel.ind_bool.
Variant option (A : Type) := Some (a : A) | None.
Register option as core.option.type.

Primitive int := #int63_type.
Register int as num.int63.type.
Variant signed := Positive (n : int) | Negative (n : int).
Register signed as num.int63.pos_neg_int63.
Record wrapper := Wrap {number : int}.
Register wrapper as num.int63.int_wrapper.
Register Wrap as num.int63.wrap_int.
Definition print w := Positive (number w).
Definition parse s := match s with Positive n => Some int n | Negative _ => None int end.
Declare Scope int_scope.
Delimit Scope int_scope with int.
Number Notation int parse print : int_scope.
Primitive add := #int63_add.
Primitive compare := #int63_compare.
Definition least := 0%int.
Definition largest := 9223372036854775807%int.
Definition computed : equal int (add largest 1%int) least := same least.

Primitive float := #float64_type.
Primitive of_int := #float64_of_uint63.
Primitive divide := #float64_div.
Definition zero := Eval compute in of_int 0%int.
Definition nan := Eval compute in divide zero zero.
Definition third := Eval compute in divide (of_int 1%int) (of_int 3%int).

Primitive string := #string_type.
Primitive make := #string_make.
Definition word := Eval compute in make 5%int 97%int.

Primitive array := #array_type.
Definition squares := [| 1%int ; 4%int ; 9%int | least : int |].

(* ---- Another library's modules ---- *)

Module Export Again := Theory Nat.
Module Word <: Monoid.
  Definition t := vector nat O.
  Definition zero := nil nat.
  Definition plus (a b : t) : t := b.
  Lemma unit : forall a : t, equal t (plus a zero) a.
  Proof. exact (fun a =>
    match a as v in vector _ n
      return match n return vector nat n -> Prop with
             | O => fun v => equal (vector nat O) (nil nat) v
             | S _ => fun _ => equal nat O O
             end v with
    | nil _ => same (nil nat)
    | cons _ _ _ => same O
    end). Qed.
  Definition double a := plus a a.
End Word.
Module OfWord := Theory Word.
Module Pairs (M N : Monoid) <: Two. Module A := M. Module B := M. End Pairs.
Module Applied. Include Theory Sealed. End Applied.
Definition uses := OfWord.all Word.zero.
Definition crossed := across (Point (S O) O O).

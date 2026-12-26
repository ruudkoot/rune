(* Rewrite rules, which rtt declines (docs/rtt.md): the reader says so. *)
#[unfold_fix] Symbol turn : forall A : Type, A.
Rewrite Rule turned := turn (forall _ : ?A, ?B) => fun x : ?A => turn ?B.

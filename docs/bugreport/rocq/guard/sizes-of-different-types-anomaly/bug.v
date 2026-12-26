(* The two branches of the inner match give p and q, whose types hold a list
   of T and a list of option T at the same place. The call is on z, which is a
   T smaller than x in both. *)
Inductive two (A B : Type) := Two : A -> B -> two A B.
Inductive T := N : two (list T) T -> two (list (option T)) T -> T | lf.

Definition t (b : bool) :=
  fix f (x : T) {struct x} : nat :=
    match x with
    | lf => 0
    | N p q =>
      match (if b return two (list (if b then T else option T)) T
             then p else q) with
      | Two _ _ _ z => f z
      end
    end.

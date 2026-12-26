(* The inner function g passes k on unchanged in all three. The first two are
   accepted; the third, where the call of g is itself the argument of the
   variable v, is refused. *)
Definition under_constructor (v : nat -> nat) :=
  fix f (n : nat) {struct n} : nat :=
    match n with
    | 0 => 0
    | S p =>
      (fix g (k : nat -> nat) (m : nat) {struct m} : nat :=
         match m with
         | 0 => k p
         | S m' => S (g k m')
         end) f p
    end.

Definition one_step_further (v : nat -> nat) :=
  fix f (n : nat) {struct n} : nat :=
    match n with
    | 0 => 0
    | S p =>
      (fix g (k : nat -> nat) (m : nat) {struct m} : nat :=
         match m with
         | 0 => k p
         | S m' => v (S (g k m'))
         end) f p
    end.

Definition under_variable (v : nat -> nat) :=
  fix f (n : nat) {struct n} : nat :=
    match n with
    | 0 => 0
    | S p =>
      (fix g (k : nat -> nat) (m : nat) {struct m} : nat :=
         match m with
         | 0 => k p
         | S m' => v (g k m')
         end) f p
    end.

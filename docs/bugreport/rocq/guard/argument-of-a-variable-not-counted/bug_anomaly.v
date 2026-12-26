(* The inner function g stands without arguments as the argument of the
   variable h. g alone is accepted; inside f the guard stops with an anomaly. *)
Definition alone :=
  fix g (a m : nat) {struct m} : nat :=
    match m with
    | 0 => a
    | S m' => (fun h : (nat -> nat -> nat) -> nat => h g) (fun k => k a m')
    end.

Definition t :=
  fix f (n : nat) {struct n} : nat :=
    match n with
    | 0 => 0
    | S p =>
      (fix g (a m : nat) {struct m} : nat :=
         match m with
         | 0 => a
         | S m' => (fun h : (nat -> nat -> nat) -> nat => h g) (fun k => k a m')
         end) 0 1
    end.

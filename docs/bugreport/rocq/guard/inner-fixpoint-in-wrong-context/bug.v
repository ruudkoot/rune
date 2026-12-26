Definition P (n : nat) : Prop := match n with 0 => True | S _ => False end.
Fixpoint R (m a : nat) {struct m} : Prop := match m with 0 => P a | S m' => R m' (S a) end.
Definition t : forall n, P n.
pose (Y := fun (G k : nat) (a m : nat) => 0).
pose (X := fun (G : forall n, P n) (k : forall a m, R m a) (a m : nat) => match m return R m a with 0 => G a | S m' => k (S a) m' end).
fix F 1. intro n. case n as [|p]. exact I.
refine ((_ : forall a m, R m a) p 1). fix h 2. exact (X F (fun a m => h a m)). Defined.
Definition bad : False := t 1.
Print Assumptions bad.

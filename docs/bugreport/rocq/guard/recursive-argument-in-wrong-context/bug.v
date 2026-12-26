Inductive T : Prop := C (f : forall A : Prop, A -> A) | D (x : T).
Inductive Loop : Prop := loop (deloop : Loop) | loop2 (deloop : Loop).
Inductive J : forall (b : bool) (c := true), Prop := j : J false.
Definition oops (u := true) := fix F (b : bool) (x : J b) (n : if b then Loop else T) {struct n} : False :=
  match x in J b0 return (nat -> nat) -> (if b0 then Loop else T) -> False with
  | j => fun _ (n1 : T) => match n1 with C f => F false j (f _ n1) | D y => F false j y end
  end (fun z => z) n.
Definition bad : False := oops false j (C (fun _ a => a)).
Print Assumptions bad.

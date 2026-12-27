(* What a function gave or raised, kept until somebody asks. *)
structure Outcome =
struct
  datatype 'a outcome = Value of 'a | Raised of exn
  fun of' f = Value (f ()) handle e => Raised e
  fun get (Value x) = x
    | get (Raised e) = raise e
end

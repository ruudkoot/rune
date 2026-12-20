(* Functor claiming FUN_SIG.

   Implements: FUN_SIG *)
functor FunFn (X : sig end) :> FUN_SIG =
struct
  val f = 5
end

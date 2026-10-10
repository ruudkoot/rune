(* Item: Section 4.9 [minor]. "Values in abstype declarations that are
   potentially polymorphic but require equality have no principal type":
   inside, eq is ''a * ''a -> bool; outside, ''a cannot be instantiated by t.
   Book: prints:true -- rule 15 does not ask the most general type: a
   derivation gives eq the type t * t -> bool inside, where t admits
   equality, and Abs leaves that type in force outside.
   Fix:  reject(equality-type) -- "most if not all SML implementations
   assign eq the type ''a * ''a -> bool", and t does not admit equality
   outside the abstype (HaMLet does the same).
   Tests: an equality function of the abstype applied outside its scope. *)
abstype t = T with
  val v = T
  fun eq (x, y) = x = y
end
val b = eq (v, v)
val () = print (if b then "true\n" else "false\n")

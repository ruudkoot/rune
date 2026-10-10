(* Item: Section 2.6 [minor]. "The only required use of op is in prefixing a
   non-infixed occurrence of an identifier which has infix status" is vague:
   do occurrences in constructor and exception bindings count as non-infixed?
   Book: ambiguous(reject(syntax)/prints:3) -- read literally the conbind
   occurrence of ++ is non-infixed and has infix status, so op is required.
   Fix:  prints:3 -- HaMLet: op is optional in constructor and exception
   bindings (it is not even allowed in the specifications of a signature).
   Tests: a datatype whose constructor is an infix identifier bound without op. *)
infix 5 ++
datatype t = ++ of int * int
val v = 1 ++ 2
val () = case v of a ++ b => print (Int.toString (a + b) ^ "\n")

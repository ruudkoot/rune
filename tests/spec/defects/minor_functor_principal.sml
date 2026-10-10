(* Item: Section 5.7 [minor]. "The presence of functors provides a form of
   explicit polymorphism which interferes with principal typing in the core
   language" (Dreyer and Blume): id cannot be polymorphic by the value
   restriction, but "assigning it type t -> t would make the program valid".
   Book: prints:3 -- rule 2 may instantiate id's undetermined type at the
   parameter's t; the applications then give int -> int and bool -> bool.
   Fix:  reject(type-mismatch) -- "almost all existing implementations
   reject the program" (HaMLet: a failure unifying int and bool); no fix to
   the rules is proposed.
   Tests: the example of the item with a print of the int result. *)
functor F (type t) = struct val id = (fn x => x) (fn x => x) end
structure A = F (type t = int)
structure B = F (type t = bool)
val a = A.id 3
val b = B.id true
val () = print (Int.toString a ^ "\n")

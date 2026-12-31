(* dump: --passes= --dump-after=lower *)
(* What a closure captures (Lower): a tuple whose parts are not made where
   it is bound (M11), since a field is taken of it (pick) or a constructor
   made of its fields (wrap), is made whole where the closure is, and the
   closure reads it from its environment and takes it apart -- the parts
   are variables of the function that binds it. What is captured has in the
   closure's function the representation that it has where the closure is
   made: an int and a real (scale), a pointer for the tuple and for a
   function of the group (e and o'), and nothing for a value of a
   variable type (const). *)
datatype u = P of int * int
fun pick (x, y) = let val p = (x + 1, y) in fn z => z + #1 p end
fun wrap (x, y) = let val p = (x + 1, y) in fn () => P p end
fun scale (n : int, r : real) = fn x => (x + n, r * r)
fun even n = let fun e k = k = 0 orelse o' (k - n) and o' k = k <> 0 andalso e (k - n) in e end
fun const c = fn () => c

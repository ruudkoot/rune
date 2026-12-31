(* A local function whose code names a type variable of the function around
   it, given to a function that is copied for what it is given: the copy, of
   the top level, may not take the code in (the compile checks it: --lint). *)

(* count is of no polymorphic type, and its code names 'a; apply is copied
   for it, and it is a value beside *)
fun apply (0, f) = f ()
  | apply (n, f) = apply (n - 1, f)
fun outer (x : 'a, z : int) =
  let fun count () = z + length ([] : 'a list)
  in (apply (3, count), count) end
val (a, f) = outer ("s", 5)
val (b, g) = outer (1, 6)
val () = print (Int.toString (a + b + f () * g ()) ^ "\n")

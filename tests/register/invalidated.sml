(* What an invalidation takes out of a stack (runtime/register/README.md,
   Invalidation): three functions that call each other hundreds deep, so that
   under --jit-stress a function's code goes while frames below return into
   it and handlers were made by it. Each level makes a list, so that
   collections walk those frames as well, which a return word left in the
   code that went stops ("a frame returns to no code"); each third one has a
   handler, which the raise at the bottom goes through or ends at. *)
exception Bottom of int

fun sum (n, x, k) = if n = 0 then raise Bottom x else let val l = [n, x, k] in (List.length l + twice (n - 1, x + 1, k)) mod 100003 end
and twice (n, x, k) = if n = 0 then raise Bottom (x + 1) else let val l = [x, k] in (2 * less (n - 1, x + 2, k) + List.length l) mod 100003 end
and less (n, x, k) =
  if n = 0 then raise Bottom (x + 2)
  else (sum (n - 1, x + 3, k) - 1) handle Bottom y => if n mod k = 0 then y + n else raise Bottom ((y + n) mod 100003)

fun total (0, t) = t
  | total (n, t) = total (n - 1, (t + (sum (n, 1, 2 + n mod 5) handle Bottom y => y)) mod 100003)

val () = print (Int.toString (total (600, 0)) ^ "\n")

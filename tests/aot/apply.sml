(* the general apply path from native code: partial applications, over-application, closures of another
   arity, in calls not in tail position *)
fun add3 a b c = a + b + c
val r = ref add3
fun pap1 () = (!r) 1                   (* a partial application of a curried function *)
fun over (f : int -> int -> int -> int) = let val g = f 10 in g 20 30 + 0 end
fun kb (x : int) = fn (a : int) => fn (b : int) => fn (c : int) => x + a + b + c
val kr = ref kb
fun overApply n = ((!kr) n 1 2 3) + 0
fun tupled (f : int * int -> int) = f (3, 4) + 0
fun go 0 acc = acc
  | go n acc = go (n - 1) (acc + over (!r) + overApply n + (pap1 ()) 2 3 + tupled (fn (a, b) => a * b))
val () = print (Int.toString (go 1000 0) ^ "\n")

(* the general apply path from native code with closures the optimiser cannot know (chosen from the command
   line's length): partial applications, over-application and closures of another arity, in calls in and not in tail
   position *)
val many = List.length (CommandLine.arguments ()) > 7
fun add3 a b c = a + b + c
fun sub3 a b c = a - b - c
val r = ref (if many then sub3 else add3)
fun kb (x : int) = fn (a : int) => fn (b : int) => fn (c : int) => x + a + b + c
fun kc (x : int) = fn (a : int) => fn (b : int) => fn (c : int) => x * a + b + c
val kr = ref (if many then kc else kb)
val pr = ref (if many then sub3 1 else add3 1)                (* a partial application *)
(* not in tail position *)
fun pap1 () = (!r) 1
fun over (f : int -> int -> int -> int) = let val g = f 10 in g 20 30 + 0 end
fun overApply n = ((!kr) n 1 2 3) + 0
fun fromPap n = ((!pr) n 2) + 0
(* in tail position *)
fun tailOver n = (!kr) n 1 2 3
fun tailPap n = (!pr) n 2
fun tailPart n = (!r) n
fun go 0 acc = acc
  | go n acc =
      go (n - 1) (acc + over (!r) + overApply n + (pap1 ()) 2 3 + fromPap n + tailOver n + tailPap n + (tailPart n) 5 6)
val () = print (Int.toString (go 1000 0) ^ "\n")

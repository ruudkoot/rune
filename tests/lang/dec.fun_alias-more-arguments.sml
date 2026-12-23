(* A curried function that is its first argument where a constant is false
   (MLton's trace.sml, cut down), bound partially applied and then called
   with every argument at once: the compiler knows what the name stands for,
   a function of one parameter that gives another back, and must not give
   that function two arguments in one call (Shake.aliases; the compiler gave
   f back for f a, from which MLton's compiler built by Rune died). *)
structure Trace =
struct
  val shouldTrace = false
  fun traceInfo (name : string, layoutArg, layoutAns, check) f a =
    if not shouldTrace then f a
    else
      let
        val _ = print (name ^ layoutArg a)
        val b = f a
      in
        print (layoutAns b);
        if check a then b else b
      end
  fun assertTrue _ = true
  fun traceAssert (name, la, ls, check) = traceInfo (name, la, ls, check)
  fun trace (name, la, ls) = traceAssert (name, la, ls, assertTrue)
end

val trace = Trace.trace ("f", Int.toString, Int.toString)
fun down (n : int) : int = trace (fn n => if n = 0 then 0 else 1 + down (n - 1)) n
val () = print (Int.toString (down 10) ^ "\n")
fun up (n : int) : int = trace (fn n => n + 1) n
val () = print (Int.toString (up (down 5)) ^ "\n")

(* the same with a function that takes two arguments and gives back one of
   one *)
val traceTwo = Trace.trace ("g", fn (a, b) => Int.toString (a + b), fn _ => "a function")
fun sum (a : int, b : int) : int -> int = traceTwo (fn (a, b) => fn c => a * 100 + b * 10 + c) (a, b)
val () = print (Int.toString (sum (1, 2) 3) ^ "\n")
val () = print (Int.toString (traceTwo (fn (a, b) => fn c => a - b - c) (9, 4) 2) ^ "\n")

(* the same without the trace, where what the name stands for is known at
   the first simplification: wrong at the default level already *)
fun pick (b, f, g) = if b then f else g
fun h (x : int) : int -> int = if x > 3 then (fn y => x + y) else (fn y => x * y)
fun k (x : int) : int -> int = fn y => x - y
val g = pick (true, h, k)
val () = print (Int.toString (g 5 6) ^ "\n")
fun loop 0 a = a
  | loop n a = loop (n - 1) (g n a)
val () = print (Int.toString (loop 5 1) ^ "\n")

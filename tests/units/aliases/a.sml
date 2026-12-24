(* Names that stand for functions of one parameter, whose results are
   functions that the units after this one call with every argument at once
   (Uncurry makes one call of f x y, where f is a value the unit declares):
   such a call must not become a call of the function the name stands for,
   which takes one (Shake.aliases, Mono.valfun). *)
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
  fun trace (name, la, ls) = traceInfo (name, la, ls, assertTrue)
end
val trace = Trace.trace ("f", Int.toString, Int.toString)
fun pick (b, f, g) = if b then f else g
(* small enough to be copied into the unit that names it, which then learns
   what it gives *)
fun second (_, f) = f
(* and not: it gives one function of three *)
fun h (x : int) : int -> int =
  if x > 3 then (fn y => x + y)
  else if x > 2 then (fn y => x * y)
  else let fun go (0, a) = a | go (n, a) = go (n - 1, a + x) in fn y => go (y, x) end
fun k (x : int) : int -> int = fn y => x - y
val direct = h
val picked = pick (true, h, k)

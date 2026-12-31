(* A local function that is given on twice, and between the two has lost a
   variable it captured: the test it was in is decided. What the compiler
   specialises on the function, and what it makes of it as a value, takes
   the variables it captures as they are then, not as they were the first
   time (docs/ir.md, specialisation) *)
fun total (f : int -> int, n : int) : int = if n <= 0 then 0 else f n + total (f, n - 1)
fun outer (a : int, b : int) : int * int =
  let
    fun inner (z : int) : int =
      let val p = (a, z) in if 1 < 2 then b * 100 + z else case p of (x, y) => x - y end
    val first = total (inner, 2)
    val pick = if 1 < 2 then inner else (fn w => w + a)
    val second = total (pick, 2)
  in (first, second) end
fun show (x, y) = print (Int.toString x ^ " " ^ Int.toString y ^ "\n")
val () = show (outer (1000, 20))
val () = show (outer (7, 1))

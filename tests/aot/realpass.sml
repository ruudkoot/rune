(* Reals and 64-bit numbers that a loop only passes on to one within it
   (select.sml, fPassed): their bits stay in a register from jump to jump,
   and are made a value where one is wanted all the same. mandel is the
   shape that wants it: ci is given to each point of a line and read by the
   loop of a point alone. sums passes two through three loops, one of which
   gives them each other's place; kept has one that leaves the loop as a
   result, choice one that is a constant on one way in, given one that a
   call's result begins; caught passes them into a loop within a handler,
   which reads them after a raise; and wide does it with 64-bit numbers, of
   more than 63 bits too. A negative zero, an infinity, a NaN and the
   smallest reals go round as well. *)
val n = List.length (CommandLine.arguments ())
val some = if n > 7 then 2 else 1
fun point (cr : real, ci : real, x : real, y : real, k : int) : int =
  if k = 60 orelse x * x + y * y > 4.0 then k
  else point (cr, ci, x * x - y * y + cr, 2.0 * x * y + ci, k + 1)
fun line (i : int, ci : real, step : real, acc : int) : int =
  if i = 0 then acc else line (i - 1, ci, step, acc + point (real i * step - 2.0, ci, 0.0, 0.0, 0))
fun mandel (j : int, size : int, step : real, acc : int) : int =
  if j = 0 then acc else mandel (j - 1, size, step, line (size, real j * step - 1.0, step, acc))
val () = print ("mandel " ^ Int.toString (mandel (60, 90, 3.0 / 90.0, 0)) ^ "\n")

fun show (what : string, xs : real list) = print (what ^ ":" ^ String.concat (List.map (fn x => " " ^ Real.toString x) xs) ^ "\n")
fun sums (a : real, b : real, count : int) : real =
  let
    fun inner (a : real, b : real, k : int, s : real) = if k = 0 then s else inner (a, b, k - 1, s * 0.5 + a - b)
    fun middle (a : real, b : real, j : int, s : real) = if j = 0 then s else middle (b, a, j - 1, inner (a, b, 3, s))
    fun outer (a : real, b : real, i : int, s : real) = if i = 0 then s else outer (a, b, i - 1, middle (a, b, i mod 4, s))
  in outer (a * 2.0, b + 1.0, count, 0.0) end
val () = show ("sums", [sums (1.5, 2.25, 20), sums (~0.0, ~1.0, 7), sums (1E300, ~1E300, 3), sums (5E~324, ~1.0, 5)])

fun kept (a : real, count : int) : real * real =
  let
    fun inner (a : real, k : int, s : real) = if k = 0 then s else inner (a, k - 1, s + a)
    fun outer (a : real, i : int, s : real) = if i = 0 then (a, s) else outer (a, i - 1, inner (a, i, s))
  in outer (a / 3.0, count, 1.0) end
val () = show ("kept", (fn (x, y) => [x, y]) (kept (10.0, 9)) @ (fn (x, y) => [1.0 / x, y]) (kept (~0.0, 4)))

fun choice (yes : bool, count : int) : real =
  let
    fun inner (a : real, k : int, s : real) = if k = 0 then s else inner (a, k - 1, s * a + 1.0)
    fun outer (a : real, i : int, s : real) = if i = 0 then s else outer (if i mod 5 = 0 then 0.25 else a, i - 1, inner (a, 2, s))
  in outer (if yes then 0.75 else ~1.5, count, 0.0) end
val () = show ("choice", [choice (some = 1, 12), choice (some = 2, 12), choice (some = 1, 3)])

val table = ref [3.5, ~2.5]
fun given (count : int) : real =
  let
    fun inner (a : real, k : int, s : real) = if k = 0 then s else inner (a, k - 1, s - a)
    fun outer (a : real, i : int, s : real) = if i = 0 then s else outer (a, i - 1, inner (a, i, s))
  in outer (List.nth (!table, count mod 2), count, 0.0) end
val () = show ("given", [given 6, given 7])

exception Odd of real
fun caught (a : real, count : int) : real =
  let
    fun inner (a : real, k : int, s : real) = if k = 0 then s else if s > 50.0 then raise Odd (s - a) else inner (a, k - 1, s + a)
    fun outer (a : real, i : int, s : real) =
      if i = 0 then s
      else outer (a, i - 1, inner (a, i, s) handle Odd x => (if List.length (!table) > some then x / 2.0 else 0.0))
  in outer (a * 1.25, count, 0.0) end
val () = show ("caught", [caught (3.0, 12), caught (~1.0, 5)])

val odd = [1.0 / 0.0, 0.0 / 0.0, ~0.0, 5E~324, 1.7976931348623157E308]
fun around (x : real, count : int) : real =
  let
    fun inner (a : real, k : int, s : real) = if k = 0 then s else inner (a, k - 1, if s > a then s else a)
    fun outer (a : real, i : int, s : real) = if i = 0 then s else outer (a, i - 1, inner (a, 2, s))
  in outer (x * 1.0, count, x + 0.0) end
val () = print ("around:" ^ String.concat (List.map (fn x => if Real.isNan (around (x, 3)) then " nan" else " " ^ Real.toString (around (x, 3))) odd) ^ "\n")

fun wide (a : Word64.word, b : Int64.int, count : int) : Word64.word * Int64.int =
  let
    fun inner (a : Word64.word, b : Int64.int, k : int, s : Word64.word, t : Int64.int) =
      if k = 0 then (s, t) else inner (a, b, k - 1, Word64.xorb (Word64.<< (s, 0w3), a) + 0w5, Int64.quot (t, 3) + b)
    fun outer (a : Word64.word, b : Int64.int, i : int, s : Word64.word, t : Int64.int) =
      if i = 0 then (s, t) else let val (s, t) = inner (a, b, i, s, t) in outer (a, b, i - 1, s, t) end
  in outer (Word64.* (a, 0w3), Int64.- (b, 1), count, 0w1, 1) end
val () = List.app (fn (a, b) => let val (s, t) = wide (a, b, 7) in print ("wide: " ^ Word64.toString s ^ " " ^ Int64.toString t ^ "\n") end)
                  [(0w5, 7), (0wxFFFFFFFFFFFFFFFF, ~4611686018427387905), (0wx8000000000000001, 4611686018427387904), (0w0, 0)]

(* The registers of a callee that no caller fills (register/README.md, The
   stack's clean part): native code's calls of functions of many registers
   that write them late, over what the frames of a recursion that returned
   have left in their slots. wide1 to wide4 call tick first, which allocates
   enough for a collection every few calls, when they have written none of
   the registers below it: a known call and one in tail position, and calls
   of closures of one parameter and of three. Then the same of partial
   applications given the rest, and of a closure given more arguments than it
   has parameters. The runner's executables with every other function left
   out of the native code run those by tier 2, tier 1 and the interpreter;
   the .vmargs has the heap checked at every collection, which reads those
   slots. *)
fun sum (l : int list) : int = case l of [] => 0 | x :: r => x + sum r
fun mess (n : int) : int =
  if n = 0 then 0
  else
    let
      val a = [n, n + 1, n + 2] val b = 1 :: a val c = 2 :: b val d = 3 :: a val e = 4 :: d
      val rest = mess (n - 1)
    in sum c + sum e + rest - sum b end
fun tick (k : int) : int = List.length (List.tabulate (60, fn i => i + k)) + k
fun wide1 (k : int, f : int -> int) : int =
  if k < 0 then wide1 (k + 100, f)
  else
    let
      val x = f k
      val a = [k, x] val b = 1 :: a val c = 2 :: b val d = 3 :: a val e = 4 :: c val g = 5 :: a val h = 6 :: g
      val y = f (x + 1)
      val i = y :: h val j = 7 :: i val l = 8 :: d val m = 9 :: e val n = y :: b
      val z = f (y + sum n)
    in sum a + sum b + sum c + sum d + sum e + sum g + sum h + sum i + sum j + sum l + sum m + sum n + z end
fun wide2 (k : int, f : int -> int) : int =
  if k < 0 then wide2 (k + 200, f)
  else
    let
      val x = f (k + 1)
      val a = [x, k] val b = 2 :: a val c = 3 :: b val d = 4 :: a val e = 5 :: c val g = 6 :: a val h = 7 :: g
      val y = f x
      val i = y :: h val j = 8 :: i val l = 9 :: d val m = 10 :: e val n = y :: b
      val z = f (y - sum n)
    in sum a - sum b + sum c - sum d + sum e - sum g + sum h - sum i + sum j - sum l + sum m - sum n + z end
fun wide3 (k : int) : int =
  if k < 0 then wide3 (k + 300)
  else
    let
      val x = tick (k + 2)
      val a = [x, x] val b = 3 :: a val c = 4 :: b val d = 5 :: a val e = 6 :: c val g = 7 :: a val h = 8 :: g
      val y = tick x
      val i = y :: h val j = 9 :: i val l = 10 :: d val m = 11 :: e val n = y :: b
    in sum a + sum b - sum c + sum d - sum e + sum g - sum h + sum i - sum j + sum l + sum m + sum n + tick y end
fun wide4 (k : int) (u : int) (v : int list) : int =
  if k < 0 then wide4 (k + 400) u v
  else
    let
      val x = tick (k + u)
      val a = x :: v val b = 4 :: a val c = 5 :: b val d = 6 :: a val e = 7 :: c val g = 8 :: a val h = 9 :: g
      val y = tick x
      val i = y :: h val j = 10 :: i val l = 11 :: d val m = 12 :: e val n = y :: b
    in sum a + sum b + sum c - sum d + sum e + sum g - sum h + sum i + sum j - sum l + sum m + sum n + tick y end
(* what gives a function: a closure of one parameter given two arguments *)
fun chooser (k : int) : int -> int =
  let val x = tick k val a = [x, k] val b = 1 :: a val c = 2 :: b
  in if sum c < 0 then wide3 else fn u => u + sum a + sum b + sum c end

val one : (int -> int) list = [wide3, fn k => k]
val three : (int -> int -> int list -> int) list = [wide4, fn k => fn u => fn v => k + u + sum v]
val curried : (int -> int -> int) list = [chooser, fn k => fn u => k + u]
val at = if List.length (CommandLine.arguments ()) > 7 then 1 else 0
val f1 = ref (List.nth (one, at))
val f3 = ref (List.nth (three, at))
val f2 = ref (List.nth (curried, at))

fun known (k : int) : int = 1 + wide1 (k - 50, tick)
fun last (k : int, u : int) : int = if u > 5 then last (k, u - 1) else wide2 (k - u - 90, tick)
fun closed (k : int) : int = 2 + (!f1) k
fun closedLast (k : int, u : int) : int = if u > 5 then closedLast (k, u - 1) else (!f1) (k + u)
fun closed3 (k : int) : int = 3 + (!f3) k 7 [k]
fun closed3Last (k : int, u : int) : int = if u > 5 then closed3Last (k, u - 1) else (!f3) k u [u, k]
fun over (k : int) : int = 4 + (!f2) k 9
fun overLast (k : int, u : int) : int = if u > 5 then overLast (k, u - 1) else (!f2) k u
fun loop (n : int, acc : int, f : int -> int) : int =
  if n = 0 then acc else loop (n - 1, (acc + mess (n mod 40) + f n) mod 1000003, f)
fun partial (n : int, acc : int, p : int list -> int) : int =
  if n = 0 then acc else partial (n - 1, (acc + mess (n mod 40) + p [n, acc]) mod 1000003, (!f3) n acc)
fun show (what : string, n : int) = print (what ^ " " ^ Int.toString n ^ "\n")
val () = show ("known", loop (60, 0, known))
val () = show ("known, last", loop (60, 0, fn k => last (k, 8)))
val () = show ("closure of one", loop (60, 0, closed))
val () = show ("closure of one, last", loop (60, 0, fn k => closedLast (k, 8)))
val () = show ("closure of three", loop (60, 0, closed3))
val () = show ("closure of three, last", loop (60, 0, fn k => closed3Last (k, 8)))
val () = show ("partial application", partial (60, 0, (!f3) 1 2))
val () = show ("more arguments", loop (60, 0, over))
val () = show ("more arguments, last", loop (60, 0, fn k => overLast (k, 8)))

(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* Rule A (mid-proposals M5) in a handler's region: scan, called once,
   from guarded's region, is put there as a loop, inside the region, so
   that its raise is a jump to the handler -- to its arm for Stop, with the
   payload (ir-and-optimization M7). retry is no loop: its call of itself
   is in a handler's region, where a call is no tail call. *)
exception Stop of int
fun scan (xs, acc : real) = case xs of [] => acc | y :: r => if y = 99 then raise Stop y else scan (r, acc * 2.0 + 0.5)
fun guarded (xs, k) =
  let val a = k * 2 val b = ((if scan (xs, 1.5) > 9.0 then a else k) handle Stop m => m * 1000)
  in a + b * k - a * a end
fun retry (n, acc) = if n = 0 then acc else (retry (n - 1, acc + 1) handle Stop m => m)
fun again (n, k) = let val a = n * 3 val b = k + 5 val c = retry (a, b) in c * a + b * k - n end
val r = (guarded ([1, 2, 3], 1), guarded ([1, 99, 4], 2), again (2, 3), again (4, 5))

(* The program of the test vm-files/limit: the exception of
   Runtime.catchStackLimit is raised at the call whose frame passes the
   limit, before the function runs. A recursion of one frame more each time
   ends in a function whose frame is larger than the recursion's, so that
   this is the first to pass the limit (--stack-size 65536): the exception
   comes there, and not at a call after it. *)
exception Overflowed
val cells = Array.tabulate (24, fn i => i)
fun large x =
  let
    val a0 = Array.sub (cells, x + 0) val a1 = Array.sub (cells, x + 1) val a2 = Array.sub (cells, x + 2) val a3 = Array.sub (cells, x + 3)
    val a4 = Array.sub (cells, x + 4) val a5 = Array.sub (cells, x + 5) val a6 = Array.sub (cells, x + 6) val a7 = Array.sub (cells, x + 7)
    val a8 = Array.sub (cells, x + 8) val a9 = Array.sub (cells, x + 9) val a10 = Array.sub (cells, x + 10) val a11 = Array.sub (cells, x + 11)
    val a12 = Array.sub (cells, x + 12) val a13 = Array.sub (cells, x + 13) val a14 = Array.sub (cells, x + 14) val a15 = Array.sub (cells, x + 15)
    val a16 = Array.sub (cells, x + 16) val a17 = Array.sub (cells, x + 17) val a18 = Array.sub (cells, x + 18) val a19 = Array.sub (cells, x + 19)
    val a20 = Array.sub (cells, x + 20) val a21 = Array.sub (cells, x + 21) val a22 = Array.sub (cells, x + 22) val a23 = Array.sub (cells, x + 23)
  in
    a0 * a23 + a1 * a22 + a2 * a21 + a3 * a20 + a4 * a19 + a5 * a18 + a6 * a17 + a7 * a16 + a8 * a15 + a9 * a14 + a10 * a13 + a11 * a12
    + a23 * a0 + a22 * a1 + a21 * a2 + a20 * a3 + a19 * a4 + a18 * a5 + a17 * a6 + a16 * a7 + a15 * a8 + a14 * a9 + a13 * a10 + a12 * a11
  end
val leaf = ref (fn (x : int) => x)
val small = ref (fn (x : int) => x)
val () = (leaf := large; small := (fn x => x + 1))   (* so that a call of what they hold is one *)
fun dive 0 = !leaf 0 + 1
  | dive n = dive (n - 1) + 1
val stage = ref ""
fun step k =
  (stage := "before";
   ignore (Runtime.catchStackLimit Overflowed);
   stage := "within"; ignore (dive k); stage := "after"; ignore (!small k); NONE) handle Overflowed => SOME (!stage)
fun probe k = case step k of NONE => if k > 5000 then "never" else probe (k + 1) | SOME s => s
(* from several depths of the stack, where the frames and the values each may be what passes it *)
fun under (0, f) = f () | under (n, f) = case under (n - 1, f) of s => s ^ ""
val () = print (String.concatWith " " (List.map (fn n => under (n, fn () => probe 1)) [0, 1, 2, 100, 101, 300]) ^ "\n")

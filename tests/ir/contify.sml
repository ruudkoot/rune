(* dump: --passes=lift --dump-after=lift *)
(* GHC's rule (Lift; ir-and-optimization M1, D15 A): a local function each
   use of which is a saturated call in tail position of the function that
   makes it becomes a join point there, before it would be lifted. k, local
   to pick, is called in tail position from both arms of an if: a join
   point. go, local to sum, calls itself, which returns to another
   continuation; inc, local to twice, is called other than in tail
   position too; and r, local to h, from a handler's region, which a jump
   out of would leave: all three are lifted, given the x they captured. *)
fun sum (xs : int list) =
  let
    fun go ([], acc) = acc
      | go (x :: rest, acc) = go (rest, acc + x)
  in go (xs, 0) end
fun pick (b, x : int) =
  let fun k y = y * x + y
  in if b then k 1 else k 2 end
fun twice (x : int) =
  let fun inc y = y + x
  in inc (inc 0) end
fun h (x : int) =
  let fun r y = if y = 0 then raise Div else y + x
  in r 1 handle Div => 0 end
val t = (sum [1, 2], pick (true, 3), twice 4, h 5)

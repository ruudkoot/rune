(* flexible records generalised whose fields' types the context holds: they
   are the record's own variables less those *)
fun g y =
  let val f = fn (r as {a, ...}) => (if true then a else y; a)
  in (f {a = y, b = 1}, f {a = y, b = "hi"}) end
fun merge (cmp : 'k * 'k -> order, xs : ('k * int) list, ys : ('k * int) list) =
  let
    fun go (a, b, acc) =
      case (a, b) of
        ([], _) => List.revAppend (acc, b)
      | (_, []) => List.revAppend (acc, a)
      | (x :: xs', y :: ys') => if cmp (#1 x, #1 y) = GREATER then go (a, ys', y :: acc) else go (xs', b, x :: acc)
  in go (xs, ys, []) end
val () = print (#1 (g "ok ") ^ String.concatWith " " (List.map (Int.toString o #2) (merge (Int.compare, [(1, 10), (3, 30)], [(2, 20)]))) ^ "\n")

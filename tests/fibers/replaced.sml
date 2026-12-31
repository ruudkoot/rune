(* Data that lives and is replaced, for a cycle of the low-pause collector to
   have its marking (tests/runner/workers.sml, paced; docs/runtime.md, What a
   cycle among several costs). Each of F fibers has an array of S slots, each a
   tree of depth D; R times it puts a new tree in one of them, and makes G cells
   of a list that it drops. So F S (2^D - 1) nodes live from the start to the
   end, what is replaced dies old, and each time a pointer of an old object is
   written over. At last the nodes that are left are counted, and their sums
   are those of the trees that each slot was given last.
   replaced [F S D R G] *)
val args = CommandLine.arguments ()
fun arg (i, d) = case List.drop (args, i) handle Subscript => nil of a :: _ => valOf (Int.fromString a) | nil => d
val f = arg (0, 8)
val s = arg (1, 16)
val d = arg (2, 7)
val r = arg (3, 200)
val g = arg (4, 200)
datatype tree = Leaf | Node of tree * int * tree
fun make (0, _) = Leaf | make (h, x) = Node (make (h - 1, x), x, make (h - 1, x))
fun count (Leaf, _, n) = n
  | count (Node (l, x, rt), y, n) = if x = y then count (rt, y, count (l, y, n + 1)) else raise Fail "a node of another tree"
fun nodes h = let fun p (0, a) = a | p (i, a) = p (i - 1, 2 * a) in p (h, 1) - 1 end
fun fill (0, l) = l | fill (i, l) = fill (i - 1, i :: l)
fun sum (nil, a) = a | sum (x :: l, a) = sum (l, a + x)
fun garbage (0, a) = a
  | garbage (n, a) = let val k = Int.min (n, 200) in garbage (n - k, a + sum (fill (k, nil), 0) mod 7) end
val right = Array.array (f, false)
val left = Atomic.new f
val all : unit Fiber.wait = Fiber.wait ()
fun fiber id () =
  let
    val slots = Array.tabulate (s, fn i => make (d, ~i))
    val last = Array.tabulate (s, fn i => ~i)
    fun loop (0, _, a) = a
      | loop (j, x, a) =
          let val x' = (x * 1103 + 12345) mod 65536
              val i = x' mod s
          in Array.update (slots, i, make (d, j)); Array.update (last, i, j); loop (j - 1, x', a + garbage (g, 0)) end
    val a = loop (r, id * 7919 + 1, 0)
    val n = Array.foldli (fn (i, t, n) => count (t, Array.sub (last, i), n)) 0 slots
  in
    Array.update (right, id, a >= 0 andalso n = s * nodes d);
    if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (all, ())) else ()
  end
val () = List.app (fn id => ignore (Fiber.spawn (fiber id))) (List.tabulate (f, fn id => id))
val () = Fiber.park all
val () = print (if Array.all (fn b => b) right then "all that is left is what was put there last\n" else "WRONG\n")

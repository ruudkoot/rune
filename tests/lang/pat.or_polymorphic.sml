(* A variable that every alternative of a val's pattern binds is as
   polymorphic as the value it is bound to: used at several types, whichever
   alternative matched (the compile checks the types: --lint). *)
datatype 'a t = A of 'a | B of 'a
val (a, b, c) =
  let val (A f | B f) = A (fn y => y) in (f 1 + 1, not (f true), f 1.5 + 1.0) end
val (A (g, xs) | B (g, xs)) = B (fn (x, y) => (y, x), [])
val () = print (Int.toString a ^ " " ^ Bool.toString b ^ " " ^ Real.toString c ^ "\n")
val () = print (#1 (g (1, "one")) ^ " " ^ Int.toString (#1 (g (true, 2))) ^ "\n")
val () = print (Int.toString (length (1 :: xs) + length ("a" :: xs)) ^ "\n")
(* a function's own: at its type variable, and at others in it *)
fun both (x : 'a) =
  let val (A (h, n) | B (h, n)) = B (fn z => [z], 2) in (h x, h n, length (h x) + n) end
val (p, q, r) = both "s"
val () = print (hd p ^ " " ^ Int.toString (hd q) ^ " " ^ Int.toString (r + #3 (both 1.0)) ^ "\n")
(* a functor's, whose copy at an application has it at the top level *)
functor F (val s : string) =
struct
  val (A k | B k) = A (fn y => (y, s))
  val both = (k 1, k "two")
end
structure S = F (val s = "s")
val () = print (Int.toString (#1 (#1 S.both)) ^ #1 (#2 S.both) ^ #2 (S.k true) ^ "\n")

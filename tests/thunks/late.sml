(* A suspension's code that goes under evaluation after a branch, not at its
   start: what it captured is read before that all the same, at its entry
   (docs/ir.md, Suspensions), since a collection of the time it is under
   evaluation keeps none of its fields. One that updates itself, and one
   that ends by a raise, whose value the exception carries. *)
structure D =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
end
val calls = ref 0
val counting = ref true
fun churn k = let fun go (0, acc) = acc | go (i, acc) = go (i - 1, i :: acc) in length (go (k, [])) end
fun sum (xs, k) =
  D.make (fn () =>
    let
      val () = if !counting then calls := !calls + 1 else ()
      val () = D.blackhole ()
      val c = churn 3000
      val v = List.foldl op + (c - 3000 + k) xs
      val () = D.update v
    in v end)
fun failing s : int D.susp =
  D.make (fn () =>
    let
      val () = if !counting then calls := !calls + 1 else ()
      val () = D.blackhole ()
    in if churn 3000 > 0 then raise Fail s else 0 end)
val t = sum (List.tabulate (5, fn i => i), 100)
val u = failing (CharVector.tabulate (32, fn i => Char.chr (65 + i mod 26)))
val () = print (Int.toString (D.force t) ^ " " ^ Int.toString (D.force t) ^ "\n")
val () = print ((Int.toString (D.force u) handle Fail s => s) ^ "\n")
val () = print (Int.toString (!calls) ^ "\n")

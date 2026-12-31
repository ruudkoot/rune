(* Section 2.6 ends the scope of a fixity directive where a let or a local
   ends; one in the body of an abstype holds after it, as one of a
   declaration's own *)
abstype set = Set of int list
with
  val empty = Set []
  infix 5 ++
  infixr 6 &
  fun n & (Set s) = Set (n :: s)
  fun (Set a) ++ (Set b) = Set (a @ b)
  fun total (Set s) = foldl op + 0 s
end
val () = print (Int.toString (total (1 & 2 & empty ++ 3 & empty)) ^ "\n")
val () =
  let abstype t = C of int with infix 4 +++ fun a +++ b = C (a - b) fun out (C n) = n end
  in print (Int.toString (out (10 +++ 2 * 3)) ^ "\n") end

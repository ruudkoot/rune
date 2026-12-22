(* the third unit: names some by their names, some after an open and some as
   another structure's, at types of its own *)
datatype colour = Red | Green | Blue of int
fun say s = print (s ^ "\n")
fun ints l = String.concatWith "," (List.map Int.toString l)
val () = say (Int.toString (Seq.fold (fn (x, y) => x + y) 0 [1, 2, 3, 4]))
val () = say (ints (Seq.build (5, fn i => i * i)))
val () = say (ints (Seq.orElse [7] (fn () => [Seq.first (fn x => x > 3) [1, 2, 3]])))
val () = say (Bool.toString (Seq.member (Blue 2, [Red, Green, Blue 1, Blue 2])))
val () = say (Bool.toString (Other.member ((1, "a"), [(2, "a"), (1, "b")])))
val () = say (Int.toString (length (Other.distinct [[1], [2], [1], [2, 3]])))
val () = say (ints (Seq.evens (fn x => x * 10) [1, 2, 3, 4, 5]))
val () = say (ints (Ints.sort [3, 1, 2]))
val () = say (String.concatWith "," (List.map (fn (k, s) => Int.toString k ^ s) (Ints.by size ["abc", "d", "ef"])))
val () = say (Table.lookup ("two", [("one", "1"), ("two", "2")]))
val () = say (Int.toString (Table.sum size ["ab", "cde"]))
val () = say (Int.toString (compose (fn x => x + 1) (fn x => x * 2) 3))
local open Table in
  val () = say (ints (fold (op ::) [] [1, 2, 3]))
end
val () = say (Int.toString (!Seq.made))
(* an exception out of a copy, whose frames are the function's own *)
fun deep n = if n = 0 then 1 + Seq.first (fn x => x > 9) [1, 2, 3] else 1 + deep (n - 1)
val _ = deep 2

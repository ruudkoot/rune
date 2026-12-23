(* a short array filled as soon as it is made: native code's stores into it
   are the fill of a new object, with no check of the index and no barrier
   (lib/native/backend/select.sml, newArray), as long as nothing between may
   collect; and are not where something may, where the array is another or
   too long, or the index is not known or not one of it. Run with a
   collection at every third allocation (newarray.vmargs), so that a store
   that wanted its barrier loses an object. *)
fun line s = print (s ^ "\n")
fun show xs = String.concatWith "," (List.map Int.toString xs)
fun showA a = String.concatWith ";" (Array.foldr (fn (xs, acc) => show xs :: acc) [] a)

(* values made before the array, a constant, a loaded field *)
fun trip (a, b as (_, b2)) =
  let val r = Array.array (3, [])
  in Array.update (r, 0, a); Array.update (r, 1, [7]); Array.update (r, 2, b2); r end
(* an allocation between the array and its last stores: the array may be old by then *)
fun between n =
  let
    val r = Array.array (4, [])
    val () = Array.update (r, 0, [n])
    val () = Array.update (r, 1, List.tabulate (n mod 4, fn i => n + i))
    val s = Array.array (2, r)
    val () = Array.update (r, 2, [n, n])
    val t = Array.array (2, [n])
    val () = Array.update (r, 3, Array.sub (t, 1))
    val () = Array.update (s, 1, r)
  in (r, s) end
(* two arrays, the first stored into once the second is made *)
fun two (x, y) =
  let val a = Array.array (2, x) val b = Array.array (2, a)
  in Array.update (a, 1, y); Array.update (b, 0, a); Array.update (a, 0, y); (a, b) end
(* an index out of it, and none *)
fun past k =
  (let val r = Array.array (3, k) in Array.update (r, 0, k + 1); Array.update (r, 3, k); Array.sub (r, 0) end handle Subscript => ~1)
  + (let val r = Array.array (3, k) in Array.update (r, ~1, k); Array.sub (r, 0) end handle Subscript => ~2)
  + (let val r = Array.array (0, k) in Array.update (r, 0, k); Array.length r end handle Subscript => ~4)
(* 64 is the longest whose stores are so; reals; the store in another block *)
fun long k =
  let val a = Array.array (64, [k]) val () = Array.update (a, 63, [k, k])
      val b = Array.array (65, [k]) val () = Array.update (b, 64, [k, k, k]) val () = Array.update (b, 65, []) handle Subscript => ()
      val c = Array.array (600, [k]) val () = Array.update (c, 599, [k + 1])
  in List.length (Array.sub (a, 63)) + List.length (Array.sub (b, 64)) + List.hd (Array.sub (c, 599)) end
fun reals x = let val a = Array.array (2, x) in Array.update (a, 1, x * 2.0); Array.update (a, 0, 0.5); Array.sub (a, 0) + Array.sub (a, 1) end
fun either (c, x, y) =
  let val a = Array.array (2, x)
  in if c then Array.update (a, 0, y) else Array.update (a, 1, y); a end
(* vectors, which the library fills so *)
fun vec (a, b) = Vector.fromList [a, b, a]

(* kept, so that what a store lost would be missed *)
val kept = List.tabulate (60, fn n => (trip ([n, n + 1], (n, [n + 2])), between n, two ([n], [n, n]), either (n mod 2 = 0, [n], [n + 1]),
                                       vec ([n], [n + 1])))
val () = List.app (fn (a, (r, s), (x, y), e, v) =>
  line (String.concatWith " | " [showA a, showA r, showA (Array.sub (s, 1)), showA (Array.sub (s, 0)), showA x, showA (Array.sub (y, 1)), showA e,
                                 show (List.concat (Vector.foldr (op ::) [] v))])) (List.filter (fn (_, (r, _), _, _, _) => length (Array.sub (r, 1)) < 3) kept)
val () = line (show (List.map past [1, 10, 100]) ^ " " ^ show (List.map long [1, 2]) ^ " " ^ Real.toString (reals 1.25))

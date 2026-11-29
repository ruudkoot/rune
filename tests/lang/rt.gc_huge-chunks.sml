(* Objects of more than half a chunk have huge chunks of their own
   (docs/runtime.md, The heap): an array's cards follow it, so young values
   stored at its far end must survive minor and full collections; a string,
   a byte array and a real array have no tables; and a byte array whose
   huge chunk is exactly a chunk's size, freed, must not be given out again
   as a chunk of the old space. Each is a little past half a chunk (1,007,616
   bytes): the ways that verify the heap at every collection forced every 101
   allocations walk all of it each time. *)
val n = 140000

(* a young value at a high index, with lists made between the stores so that
   minor collections run while the array holds them *)
val a : int list option array = Array.array (n, NONE)
fun young k = List.tabulate (k mod 7 + 1, fn i => k + i)
fun round r =
  if r > 30 then ()
  else
    (Array.update (a, n - 1 - r * 4099, SOME (young r));
     ignore (List.tabulate (5000, fn i => i));
     if r mod 8 = 0 then Runtime.collect () else ();
     round (r + 1))
val () = round 1
fun sumOf NONE = 0
  | sumOf (SOME l) = List.foldl (op +) 0 l
val total = Array.foldl (fn (x, s) => s + sumOf x) 0 a
val () = print ("array " ^ Int.toString (Array.length a) ^ " " ^ Int.toString total ^ " " ^
  Int.toString (sumOf (Array.sub (a, n - 1 - 30 * 4099))) ^ "\n")

(* an array filled with a young value: every field must follow it *)
val v = Array.array (n, [n, n + 1])
val () = ignore (List.tabulate (20000, fn i => i))
val () = Runtime.collect ()
val () = print ("filled " ^ Int.toString (List.foldl (op +) 0 (Array.sub (v, 0)) + List.foldl (op +) 0 (Array.sub (v, n - 1))) ^ "\n")

(* a vector, a string, a byte array and a real array of huge chunks *)
val vec = Vector.tabulate (n, fn i => i * 2)
val s = String.concat (List.tabulate (240, fn i => CharVector.tabulate (5000, fn j => Char.chr (97 + (i + j) mod 26))))
val b = Word8Array.array (1200000, 0w7)
val () = Word8Array.update (b, 1199999, 0w9)
val r = RealArray.array (n, 0.5)
val () = RealArray.update (r, n - 1, 2.0)
val () = Runtime.collect ()
val () = print ("others " ^ Int.toString (Vector.sub (vec, n - 1)) ^ " " ^ Int.toString (String.size s) ^ " " ^
  str (String.sub (s, String.size s - 1)) ^ " " ^ Word8.toString (Word8Array.sub (b, 1199999)) ^ " " ^
  Real.toString (RealArray.sub (r, n - 1) + RealArray.sub (r, 0)) ^ "\n")

(* byte arrays whose huge chunks are each exactly 2 MiB, made and dropped,
   then small objects enough to take chunks of the old space again *)
fun exact k =
  if k = 0 then ()
  else (ignore (CharArray.array (2092984, #"x")); Runtime.collect (); exact (k - 1))
val () = exact 2
val l = List.tabulate (100000, fn i => (i, i + 1))
val () = Runtime.collect ()
val () = print ("pool " ^ Int.toString (List.foldl (fn ((x, y), s) => s + x + y) 0 l) ^ " " ^
  Int.toString (total - Array.foldl (fn (x, s) => s + sumOf x) 0 a) ^ "\n")

(* Objects of more than half a chunk have huge chunks of their own
   (docs/runtime.md, The heap): an array's cards follow it, so young values
   stored at its far end must survive minor and full collections; a string,
   a byte array and a real array have no tables; and a byte array whose
   huge chunk is exactly a chunk's size, freed, must not be given out again
   as a chunk of the old space (nor of the large-object space).

   Where huge begins (runtime/gc/gc.h; chunk.c, chunk_size_for): a chunk
   is 2 MiB, 2,097,152 bytes, and its tables, in front of its payload, are
   CHUNK_TABLES(2 MiB) = 128 + 4,096 + 64 + 8,192 + 1,536 + 8 + 32,768 +
   32,768 + 512 = 80,072 bytes, 81,920 rounded up to a page; so a chunk
   holds at most CHUNK_ROOM = 2,015,232 bytes, and an object of more than
   half of that, 1,007,616 bytes, gets a huge chunk of its own. An object
   is an 8-byte header and its payload rounded up to 8 bytes: an array, a
   vector or a real array is huge from 125,952 elements, a string or a byte
   array from 1,007,609 bytes. Those below are some 20% past that; the
   array of young values is past 2 MiB besides, so that its last 18,369
   fields lie past the first 2 MiB of its chunk (its object begins 4 KiB
   in, after the header page), where no chunk of 2 MiB has a card.

   The ways of --gc-verify check the whole heap and the stack at every
   collection, and --gc-stress makes one at every 101st allocation, so the
   test makes few objects while the huge ones live, and nothing recurses
   deeply. What it drops so that minor collections come is more than the
   largest nursery (8 MiB) holds, so that one comes on every way with a
   nursery, in steps of two byte arrays: one of 968 bytes, which is small
   on every such way, and one of 4,008, which is small where the nursery
   is 64 KiB or more and large where it is 8 or 4 KiB (a large object is
   one of a quarter of the nursery or more, and of 8 KiB or more:
   runtime/gc/minor.c), so that a small nursery fills, and is checked,
   less often. *)

(* k steps of two byte arrays made and dropped; the ref holds the last, so
   that none is optimized away *)
val dropped = ref (Word8Array.array (1, 0w0))
fun drop k =
  if k = 0 then ()
  else
    (dropped := Word8Array.array (960, Word8.fromInt k);
     dropped := Word8Array.array (4000, Word8.fromInt k);
     drop (k - 1))

(* an array filled with a young value: every field must follow it, through
   a minor collection (1,690 steps, 8,409,440 bytes) and a full one. The
   objects of this part and the next are dropped once their line is
   printed, so that --gc-verify has less to check after them. *)
val m = 150000
fun filled () =
  let val v = Array.array (m, [m, m + 1])
  in
    drop 1690;
    Runtime.collect ();
    print ("filled " ^ Int.toString (List.foldl (op +) 0 (Array.sub (v, 0)) +
                                     List.foldl (op +) 0 (Array.sub (v, m - 1))) ^ "\n")
  end
val () = filled ()

(* a vector, a string, a byte array and a real array of huge chunks *)
fun others () =
  let
    val vec = Vector.tabulate (m, fn i => i * 2)
    val s = String.concat (List.tabulate (240, fn i =>
              CharVector.tabulate (5000, fn j => Char.chr (97 + (i + j) mod 26))))
    val b = Word8Array.array (1200000, 0w7)
    val () = Word8Array.update (b, 1199999, 0w9)
    val r = RealArray.array (m, 0.5)
    val () = RealArray.update (r, m - 1, 2.0)
  in
    Runtime.collect ();
    print ("others " ^ Int.toString (Vector.sub (vec, m - 1)) ^ " " ^ Int.toString (String.size s) ^ " " ^
      str (String.sub (s, String.size s - 1)) ^ " " ^ Word8.toString (Word8Array.sub (b, 1199999)) ^ " " ^
      Real.toString (RealArray.sub (r, m - 1) + RealArray.sub (r, 0)) ^ "\n")
  end
val () = others ()

(* twenty young values, at n - 1 - 1499 r for r from 0: the first 13 past
   the first 2 MiB of the chunk (at 262,011 or above for r <= 12, and field
   261,631 is the first there), the other 7 below. Between two stores 130
   steps are dropped, so that over the first 13 more than 8 MiB is (13 *
   130 * 4,976 = 8,409,440 bytes), and a minor collection runs while the
   array holds a young value there; a full collection follows the 13th
   store and the last. *)
val n = 280000
val a : int list option array = Array.array (n, NONE)
fun young r = List.tabulate (r mod 7 + 1, fn i => 1000 * (r + 1) + i)
fun at r = n - 1 - r * 1499
fun round r =
  if r = 20 then ()
  else
    (Array.update (a, at r, SOME (young r));
     drop 130;
     if r = 12 orelse r = 19 then Runtime.collect () else ();
     round (r + 1))
val () = round 0
fun sumOf NONE = 0
  | sumOf (SOME l) = List.foldl (op +) 0 l
val stores = Array.foldl (fn (x, k) => if isSome x then k + 1 else k) 0 a
val total = Array.foldl (fn (x, s) => s + sumOf x) 0 a
val () = print ("array " ^ Int.toString (Array.length a) ^ " " ^ Int.toString stores ^ " " ^ Int.toString total ^ " " ^
  Int.toString (sumOf (Array.sub (a, at 0))) ^ " " ^ Int.toString (sumOf (Array.sub (a, at 12))) ^ " " ^
  Int.toString (sumOf (Array.sub (a, at 19))) ^ "\n")

(* byte arrays whose huge chunks are each exactly 2 MiB -- 8 + 2,092,984
   bytes, 2,093,056 rounded up to a page, after the header page of 4 KiB,
   and no tables -- made and dropped; then byte arrays of 4,008 bytes
   held, 3,300 of them, 13.2 MB: where the nursery is 64 KiB or more they
   are small, and the old space takes 6.6 chunks' room again for them,
   and where it is smaller they are large, and the large-object space takes
   6.7 chunks of 492 units of 4 KiB -- each from the pool where it has one *)
fun exact k =
  if k = 0 then ()
  else (ignore (CharArray.array (2092984, #"x")); Runtime.collect (); exact (k - 1))
val () = exact 4
fun held (0, l) = l
  | held (k, l) = held (k - 1, Word8Array.array (4000, Word8.fromInt k) :: l)
val l = held (3300, [])
val () = Runtime.collect ()
fun ends (x, s) = s + Word8.toInt (Word8Array.sub (x, 0)) + Word8.toInt (Word8Array.sub (x, 3999))
val () = print ("pool " ^ Int.toString (List.length l) ^ " " ^ Int.toString (List.foldl ends 0 l) ^ " " ^
  Int.toString (total - Array.foldl (fn (x, s) => s + sumOf x) 0 a) ^ "\n")

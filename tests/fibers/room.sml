(* A fiber that reads a whole file of three megabytes, again and again, and one
   that makes arrays as large, in a heap that holds one such (its
   --heap-limit): what the heap has no room for raises Size, a read with
   nothing read, whether it is told so before it reads or finds that another
   worker's fiber has taken the room since (vm_try_room, runtime/heap.c).
   Neither ends the program, and what is read is whole. *)
val file = "room.bin"
val long = 3 * 1024 * 1024
val block = Word8Vector.tabulate (4096, fn i => Word8.fromInt (i * 7 + i div 256))
val () =
  let
    val out = BinIO.openOut file
    fun blocks 0 = () | blocks n = (BinIO.output (out, block); blocks (n - 1))
  in blocks (long div 4096); BinIO.closeOut out end
val wrong = Atomic.new 0 and over = Atomic.new false
fun add c = ignore (Atomic.fetchAdd (c, 1))
(* some of the bytes, the last among them *)
fun whole v =
  let fun same i = i >= long orelse (Word8Vector.sub (v, i) = Word8Vector.sub (block, i mod 4096) andalso same (i + 4099))
  in Word8Vector.length v = long andalso Word8Vector.sub (v, long - 1) = Word8Vector.sub (block, 4095) andalso same 0 end
fun start v = Word8Vector.length v = 10 andalso Word8Vector.foldli (fn (i, b, ok) => ok andalso b = Word8Vector.sub (block, i)) true v
(* The file by one call, until that was done n times, and what the next call
   reads: its end or, where the first was refused, its first bytes *)
fun reads 0 = Atomic.set (over, true)
  | reads n =
      let
        val (BinPrimIO.RD {readVec, close, ...}, _) = BinIO.StreamIO.getReader (BinIO.getInstream (BinIO.openIn file))
        val first = SOME (whole (valOf readVec (long + 1))) handle Size => NONE
        val next = valOf readVec 10
      in
        if (case first of SOME good => good andalso Word8Vector.length next = 0 | NONE => start next) then () else add wrong;
        close ();
        reads (if isSome first then n - 1 else n)
      end
(* some of n numbers, which takes a while *)
fun sum (n, i, s) = if i >= n then s else sum (n, i + 1, (s * 3 + i) mod 1000003)
(* arrays, each held for a tenth of the time between two. The rest has to be
   long: where it was some 60 microseconds of compiled code the collections of
   the two fell in step, and the one that reads was refused thousands of times
   on end *)
fun makes () =
  if Atomic.get over then ()
  else
    ((let val a = Word8Array.array (long, 0w1)
      in if Word8Array.sub (a, sum (20000, 0, 0)) <> 0w1 then add wrong else () end) handle Size => ();
     if sum (200000, 0, 0) < 0 then add wrong else ();
     makes ())
val () = ignore (Fiber.spawn makes)
val () = reads 40
val () = OS.FileSys.remove file
val () = print (Int.toString (Atomic.get wrong) ^ " wrong\n")

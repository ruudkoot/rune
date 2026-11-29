(* Bytes a read would get that the heap cannot hold raise Size
   (docs/runtime.md, What a program may have): under --heap-limit (its
   .vmargs: 4 MiB) a file of 6,000,000 bytes, read whole by a reader's
   readVec, which can tell what the file has and refuses before it reads,
   and by Posix.IO.readVec, which reads and then puts the file back. A
   file is put back where it was, so the next read gives its first bytes;
   a count past String.maxSize is Size before anything. *)
val length = 6000000
val piece = 60000
fun block i = CharVector.tabulate (piece, fn j => Char.chr (65 + (i + j div 1000) mod 26))
val path = OS.FileSys.tmpName ()
val () =
  let
    val out = BinIO.openOut path
    fun go i = if i * piece >= length then () else (BinIO.output (out, Byte.stringToBytes (block i)); go (i + 1))
  in go 0; BinIO.closeOut out end
val front = String.substring (block 0, 0, 5)
fun tried what f = print (what ^ ": " ^ (f () handle Size => "Size") ^ "\n")
fun again what got = print (what ^ ", then: " ^ Bool.toString (got = front) ^ "\n")

val () =
  case BinIO.StreamIO.getReader (BinIO.getInstream (BinIO.openIn path)) of
    (BinPrimIO.RD {readVec = SOME readVec, close, ...}, _) =>
      (tried "readVec 50000000" (fn () => Int.toString (Word8Vector.length (readVec 50000000)));
       tried "readVec 6000000" (fn () => Int.toString (Word8Vector.length (readVec length)));
       tried "readVec past maxSize" (fn () => Int.toString (Word8Vector.length (readVec (String.maxSize + 1))));
       again "readVec" (Byte.bytesToString (readVec 5));
       close ())
  | _ => print "no readVec\n"

val () =
  let val fd = Posix.FileSys.openf (path, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])
  in
    tried "Posix.IO.readVec 50000000" (fn () => Int.toString (Word8Vector.length (Posix.IO.readVec (fd, 50000000))));
    print ("at: " ^ Position.toString (Posix.IO.lseek (fd, 0, Posix.IO.SEEK_CUR)) ^ "\n");
    again "Posix.IO.readVec" (Byte.bytesToString (Posix.IO.readVec (fd, 5)));
    Posix.IO.close fd
  end

(* what the heap can hold is read: the file in pieces less than the limit *)
val () =
  let
    val f = BinIO.openIn path
    fun go (k, sum) =
      let val v = BinIO.inputN (f, 1000000)
      in if Word8Vector.length v = 0 then (k, sum) else go (k + 1, sum + Word8Vector.length v) end
    val (k, sum) = go (0, 0)
  in BinIO.closeIn f; print ("in pieces: " ^ Int.toString k ^ " of " ^ Int.toString sum ^ "\n") end
val () = OS.FileSys.remove path

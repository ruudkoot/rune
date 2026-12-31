(* The entries of PrimIO that do not wait, of the readers and writers that
   the library makes of files and descriptors: canInput, readVecNB and block,
   canOutput and writeVecNB; and what TextIO.canInput says by them. A pipe is
   made the standard input, so that every system can run it. *)
structure IO' = Posix.IO
structure FS = Posix.FileSys
fun bool b = Bool.toString b
fun text NONE = "would wait" | text (SOME s) = "\"" ^ String.toString s ^ "\""
fun number NONE = "NONE" | number (SOME n) = "SOME " ^ Int.toString n
fun say (what, s) = print (what ^ ": " ^ s ^ "\n")
fun put (fd, s) = ignore (IO'.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes s)))

(* readers of descriptors *)
val () =
  let
    val {infd, outfd} = IO'.pipe ()
    val TextPrimIO.RD {readVecNB, canInput, block, ...} = IO'.mkTextReader {fd = infd, name = "text", initBlkMode = true}
    val BinPrimIO.RD {readVecNB = readBytes, canInput = canBytes, ...} = IO'.mkBinReader {fd = infd, name = "bytes", initBlkMode = true}
    val read = valOf readVecNB and ready = valOf canInput
  in
    say ("an empty pipe is ready", bool (ready ()));
    say ("  its text", text (read 10));
    say ("  its bytes", text (Option.map Byte.bytesToString (valOf readBytes 10)));
    say ("  no bytes of it", text (read 0));
    put (outfd, "abcdef");
    valOf block ();
    say ("a pipe with six is ready", bool (ready () andalso valOf canBytes ()));
    say ("  four of them", text (read 4));
    say ("  the rest", text (Option.map Byte.bytesToString (valOf readBytes 10)));
    say ("  no more", text (read 10));
    IO'.close outfd;
    valOf block ();
    say ("a pipe nobody writes to is ready", bool (ready ()));
    say ("  its end", text (read 10));
    IO'.close infd
  end

(* the standard input, by its reader and by its stream *)
val () =
  let
    val {infd, outfd} = IO'.pipe ()
    val () = IO'.dup2 {old = infd, new = FS.stdin}
    val () = IO'.close infd
    val input = TextIO.stdIn
  in
    say ("canInput of an empty pipe", number (TextIO.canInput (input, 5)));
    put (outfd, "two\nlines\n");
    say ("canInput of ten bytes", number (TextIO.canInput (input, 5)));
    say ("  the first line", text (TextIO.inputLine input));
    say ("  what the stream has", number (TextIO.canInput (input, 100)));
    say ("  the second line", text (TextIO.inputLine input));
    say ("  nothing behind it", number (TextIO.canInput (input, 1)));
    IO'.close outfd;
    say ("  its end", number (TextIO.canInput (input, 1)));
    say ("  no line there", bool (not (isSome (TextIO.inputLine input))))
  end

(* files, whose readers have the same, and are closed *)
val name = OS.FileSys.tmpName ()
val () =
  let
    val out = TextIO.openOut name
    val (TextPrimIO.WR {writeVecNB, canOutput, ...}, _) = TextIO.StreamIO.getWriter (TextIO.getOutstream out)
  in
    say ("a file can be written to", bool (valOf canOutput ()));
    say ("  as much as there is", number (valOf writeVecNB (CharVectorSlice.full "a file's line\n")));
    TextIO.closeOut out
  end
val () =
  let
    val file = BinIO.openIn name
    val (BinPrimIO.RD {readVecNB, canInput, close, ...}, _) = BinIO.StreamIO.getReader (BinIO.getInstream file)
    val read = Option.map Byte.bytesToString o valOf readVecNB
  in
    say ("a file is ready", bool (valOf canInput ()));
    say ("  its bytes", text (read 100));
    say ("  its end", text (read 100) ^ ", ready " ^ bool (valOf canInput ()));
    close ();
    say ("  closed", (text (read 1)) handle IO.Io {function, cause = IO.ClosedStream, ...} => function ^ " raises ClosedStream")
  end
val () = OS.FileSys.remove name

(* a pipe is filled without a wait, and has room again once it is read;
   where the system cannot tell the writer says so *)
val () =
  let
    val {infd, outfd} = IO'.pipe ()
    val TextPrimIO.WR {writeVecNB, canOutput, block, ...} =
      IO'.mkTextWriter {fd = outfd, name = "pipe", appendMode = false, initBlkMode = true, chunkSize = 4096}
    val piece = CharVectorSlice.full (CharVector.tabulate (3000, fn i => Char.chr (97 + i mod 26)))
  in
    case (writeVecNB, canOutput, block) of
      (SOME write, SOME ready, SOME wait) =>
        let
          fun fill n = case write piece of NONE => n | SOME k => fill (n + k)
          val n = fill 0
          fun drain k = if k >= n then () else drain (k + Word8Vector.length (IO'.readVec (infd, 4096)))
        in
          say ("a pipe takes something and no more", bool (n >= 512 andalso not (ready ())));
          drain 0; wait ();
          say ("  and once it is read again", bool (ready () andalso isSome (write piece)))
        end
    | (NONE, NONE, NONE) => (say ("a pipe takes something and no more", "true"); say ("  and once it is read again", "true"))
    | _ => say ("a pipe", "WRONG");
    IO'.close infd; IO'.close outfd
  end

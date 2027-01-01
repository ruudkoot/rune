(* The entries of PrimIO that do not wait, and block, which waits as its fiber
   alone, of the readers and writers that the library makes; and that what is
   asked of the standard input is asked where it can be read (runtime/files.c,
   file_ready, file_asks). *)
val stat = _prim "fiber_stat" : int -> int
val live = 0 val ready = 1 val outside = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
structure IO' = Posix.IO
structure FS = Posix.FileSys
(* what is said is kept until the standard output is itself again *)
val said = ref ([] : string list)
fun say s = said := s :: !said
(* two fibers that each write one thing and then read the other's: a call of
   the runtime between, so that of two workers' at least one sees both *)
fun met () = ignore ((_prim "fiber_stat" : int -> int) 0)
fun later f =
  let
    val got = ref NONE and who = ref NONE
    fun get () = case !got of SOME s => s | NONE => let val w = Fiber.wait () in who := SOME w; met (); case !got of SOME s => s | NONE => Fiber.park w end
  in
    ignore (Fiber.spawn (fn () => let val s = f () handle e => exnMessage e in got := SOME s; met (); case !who of SOME w => ignore (Fiber.unpark (w, s)) | NONE => () end));
    get
  end
fun put (fd, s) = ignore (IO'.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes s)))
fun text NONE = "would wait" | text (SOME s) = "\"" ^ String.toString s ^ "\""
fun count n = " with " ^ Int.toString n ^ " waiting"

(* a descriptor that does not wait: its reader does, and its writer *)
val {infd, outfd} = IO'.pipe ()
val () = List.app (fn fd => IO'.setfl (fd, IO'.O.nonblock)) [infd, outfd]
fun reader (TextPrimIO.RD {readVec, readVecNB, block, canInput, ...}) = (valOf readVec, valOf readVecNB, valOf block, valOf canInput)
val (read, try, block, _) = reader (IO'.mkTextReader {fd = infd, name = "in", initBlkMode = false})
val (write, tryWrite, room, waitRoom) =
  case IO'.mkTextWriter {fd = outfd, name = "out", initBlkMode = false, appendMode = false, chunkSize = 4096} of
    TextPrimIO.WR {writeVec, writeVecNB, canOutput, block, ...} => (valOf writeVec, valOf writeVecNB, valOf canOutput, valOf block)
val a = later (fn () => (block (); "it is ready: " ^ text (try 100)))
val b = later (fn () => "then " ^ text (SOME (read 100)))
val () = drain ()
val n = stat outside
val () = say ("nothing yet: " ^ text (try 100) ^ count n)
val () = put (outfd, "one")
val () = say (a ())
val () = put (outfd, "two")
val () = say (b ())
(* until there is no room for a character: of a piece of a few the system takes all or nothing *)
fun fill (k, size) =
  case tryWrite (CharVectorSlice.full (CharVector.tabulate (size, fn _ => #"x"))) of
    SOME n => fill (k + n, size)
  | NONE => if size = 1 then k else fill (k, 1)
val full = fill (0, 3000)
val c = later (fn () => (waitRoom (); "there is room: " ^ Bool.toString (room ())))
val d = later (fn () => "and it is written: " ^ Int.toString (write (CharVectorSlice.full "last")))
val () = drain ()
val () = say ("it is full: " ^ Bool.toString (full >= 512 andalso not (room ())) ^ count (stat outside))
fun empty k = if k = 0 then () else empty (k - size (read (Int.min (k, 4096))))
val () = empty full
val () = say (c ())
val () = say (d ())
val () = say (text (SOME (read 100)))
val () = List.app IO'.close [infd, outfd]

(* the standard streams on pipes: what is written to the stream, which keeps
   it where print would not, is there when a fiber waits to be able to read the
   answer, by OS.IO.poll or by block *)
val itself = IO'.dup FS.stdout
val () = TextIO.flushOut TextIO.stdOut
val answers = IO'.pipe () and asked = IO'.pipe ()
val () = (IO'.dup2 {old = #infd answers, new = FS.stdin}; IO'.dup2 {old = #outfd asked, new = FS.stdout})
val () = List.app IO'.close [#infd answers, #outfd asked]
val (_, seen, _, _) = reader (IO'.mkTextReader {fd = #infd asked, name = "asked", initBlkMode = true})
val () = TextIO.output (TextIO.stdOut, "a poll? ")
val a = later (fn () => case OS.IO.poll ([OS.IO.pollIn (valOf (OS.IO.pollDesc (FS.fdToIOD FS.stdin)))], NONE) of [_] => "polled" | _ => "WRONG")
val () = drain ()
val () = say ("asked: " ^ text (seen 100) ^ count (stat outside))
val () = put (#outfd answers, "yes\n")
val () = say (a () ^ ", " ^ text (TextIO.inputLine TextIO.stdIn))
(* who reads the stream while another waits for it finds nothing *)
val a = later (fn () => "a line: " ^ text (TextIO.inputLine TextIO.stdIn))
val () = drain ()
val () = say ("another reads: " ^ (case TextIO.canInput (TextIO.stdIn, 1) of NONE => "nothing to be had" | SOME n => "WRONG " ^ Int.toString n) ^ count (stat outside))
val () = put (#outfd answers, "that one's\nand ours\n")
val () = say (a ())
val () = say ("what is left: " ^ (case TextIO.canInput (TextIO.stdIn, 100) of SOME n => Int.toString n | NONE => "WRONG"))
val () = say (text (TextIO.inputLine TextIO.stdIn))
val (read, _, block, can) = reader (#1 (TextIO.StreamIO.getReader (TextIO.getInstream TextIO.stdIn)))
(* and so does who asks whether there is more to read, when what another waits
   for has come and that one has not had its turn yet *)
val a = later (fn () => "read by one: " ^ text (SOME (read 100)))
val () = drain ()
val () = put (#outfd answers, "its own")
val () = say ("ready for another " ^ Bool.toString (can ()))
val () = say (a ())
val () = TextIO.output (TextIO.stdOut, "block? ")
val a = later (fn () => (block (); "blocked until " ^ Bool.toString (can ())))
val () = drain ()
val () = say ("asked: " ^ text (seen 100) ^ ", ready " ^ Bool.toString (can ()) ^ count (stat outside))
val () = IO'.close (#outfd answers)
val () = say (a ())
val () = (IO'.dup2 {old = itself, new = FS.stdout}; IO'.close itself)
val () = List.app (fn s => print (s ^ "\n")) (List.rev (!said))
val () = drain ()
val () = print (Int.toString (stat live) ^ " fiber is left, " ^ Int.toString (stat outside) ^ " waits\n")

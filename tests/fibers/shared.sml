(* A program with fibers that shares its standard input and output with C's
   stdio (runtime/files.c, files_share): a question that C printed is seen
   before the answer that a fiber waits for; what C read ahead of a file is
   given back before a fiber reads on, also where the standard input was a
   pipe that a fiber waited for and is a file since; and what fibers wrote
   before the library was opened comes before what C prints. Each case is a
   child, whose standard input and output are pipes of the program's. *)
structure IO = Posix.IO
structure FS = Posix.FileSys
structure P = Posix.Process
val stat = _prim "fiber_stat" : int -> int
fun again (s, n) = if size s >= n then String.substring (s, 0, n) else again (s ^ s, n)
val big = again ("0123456789abcdef", 200000)

(* putchar and getchar (): C's, or where there is no foreign interface, or no
   libc.so.6, what the program has for them; asked for in the child alone,
   since a process that has opened a library cannot fork *)
fun there () = RuneForeign.available () andalso ((ignore (RuneForeign.openLibrary "libc.so.6"); true) handle RuneForeign.Error _ => false)
fun stdio () =
  if not (there ()) then
    ((ignore (RuneForeign.openLibrary "none") handle RuneForeign.Error _ => ());
     (fn c => print (str c), fn () => case TextIO.input1 TextIO.stdIn of SOME c => Char.ord c | NONE => ~1))
  else
    let
      val library = RuneForeign.openLibrary "libc.so.6"
      fun function (name, arguments) =
        RuneForeign.prepare {symbol = RuneForeign.symbol (library, name), abi = 0, result = RuneForeign.SInt32, arguments = arguments}
      val putchar = function ("putchar", [RuneForeign.SInt32]) and getchar = function ("getchar", [])
    in
      (fn c => ignore (RuneForeign.invoke (putchar, [RuneForeign.Signed (Int64.fromInt (Char.ord c))])),
       fn () => Word64.toIntX (PackWord64Little.subVec (Byte.stringToBytes (#bytes (RuneForeign.invoke (getchar, []))), 0)))
    end
fun puts putchar s = List.app putchar (String.explode s)

fun bytes s = Word8VectorSlice.full (Byte.stringToBytes s)
(* f in a child; what the program does with the two ends of it *)
fun child (name, f, talk) =
  let
    val answers = IO.pipe () and said = IO.pipe ()
  in
    case P.fork () of
      NONE => (IO.close (#outfd answers); IO.close (#infd said);
               IO.dup2 {old = #infd answers, new = FS.stdin}; IO.dup2 {old = #outfd said, new = FS.stdout};
               IO.close (#infd answers); IO.close (#outfd said);
               f (); OS.Process.exit OS.Process.success)
    | SOME pid =>
        let
          val () = (IO.close (#infd answers); IO.close (#outfd said))
          (* what the child says, until it has said s or says nothing for ten seconds *)
          fun hears s =
            let
              val desc = OS.IO.pollIn (valOf (OS.IO.pollDesc (FS.fdToIOD (#infd said))))
              fun go got =
                if String.isSuffix s got then got
                else if List.null (OS.IO.poll ([desc], SOME (Time.fromSeconds 10))) then got ^ " AND NO MORE"
                else case Byte.bytesToString (IO.readVec (#infd said, 60000)) of "" => got ^ " AND THE END" | more => go (got ^ more)
            in go "" end
          val () = talk (hears, fn s => ignore (IO.writeVec (#outfd answers, bytes s)))
          val () = IO.close (#outfd answers)
          val status = case #2 (P.waitpid (P.W_CHILD pid, [])) of P.W_EXITED => "0" | P.W_EXITSTATUS w => Word8.toString w | _ => "WRONG"
        in IO.close (#infd said); print (name ^ ": " ^ status ^ "\n") end
  end

(* the question is C's, of which the VM's own buffer knows nothing *)
val () = child ("a question of C's",
  fn () =>
    let
      val (putchar, _) = stdio ()
      val _ = Fiber.spawn (fn () => ())
    in puts putchar "name? "; print ("hello " ^ valOf (TextIO.inputLine TextIO.stdIn)) end,
  fn (hears, say) => (print (hears "name? " ^ "\n"); say "world\n"; print (hears "world\n")))

(* the first read waits for a pipe, while another fiber prints by C; the
   others are of a file, where C has been before *)
val name = OS.FileSys.tmpName ()
fun line n = StringCvt.padLeft #"0" 7 (Int.toString n) ^ "\n"
val () =
  let val out = TextIO.openOut name
  in TextIO.output (out, String.concat (List.tabulate (600, line))); TextIO.closeOut out end
val () = child ("a pipe, and then a file",
  fn () =>
    let
      val (putchar, getchar) = stdio ()
      fun other () = if stat 10 > 0 then puts putchar "C meanwhile\n" else (Fiber.yield (); other ())
      val _ = Fiber.spawn (fn () => (other (); TextIO.flushOut TextIO.stdOut))
      val () = print ("read " ^ valOf (TextIO.inputLine TextIO.stdIn))
      val file = FS.openf (name, FS.O_RDONLY, FS.O.flags [])
      val () = (IO.dup2 {old = file, new = FS.stdin}; IO.close file)
      val () = print ("C reads " ^ Int.toString (getchar () - 48) ^ "\n")
      val () = print ("the program reads " ^ valOf (TextIO.inputLine TextIO.stdIn))
      (* the stream asks where the file is before it reads, which gives
         back as well; its reader's readVec does not *)
      val () = print ("C reads " ^ Int.toString (getchar () - 48) ^ "\n")
      val (TextPrimIO.RD {readVec, ...}, had) = TextIO.StreamIO.getReader (TextIO.getInstream TextIO.stdIn)
      fun all got = case valOf readVec 4096 of "" => String.concat (rev got) | more => all (more :: got)
      val rest = all [had]
    in print ("in all " ^ Int.toString (9 + size rest) ^ " bytes, the last " ^ String.extract (rest, size rest - 8, NONE)) end,
  fn (hears, say) => (print (hears "C meanwhile\n"); say "a line\n"; print (hears "0599\n")))
val () = OS.FileSys.remove name

(* a callback of C's, in which no fiber may wait: what it writes to the
   standard error is more than the pipe holds, and the thread waits *)
val () = child ("a callback",
  fn () =>
    let
      val () = IO.dup2 {old = FS.stdout, new = FS.stderr}
      val _ = Fiber.spawn (fn () => ())
      fun says () = (TextIO.output (TextIO.stdErr, big); TextIO.output (TextIO.stdErr, "its end\n"))
    in
      (if not (there ()) then says () else
      let
        val library = RuneForeign.openLibrary "libc.so.6"
        val word = if #pointerBytes (RuneForeign.target ()) = 4 then RuneForeign.UInt32 else RuneForeign.UInt64
        val qsort = RuneForeign.prepare {symbol = RuneForeign.symbol (library, "qsort"), abi = 0, result = RuneForeign.Void,
                                         arguments = [RuneForeign.Pointer, word, word, RuneForeign.Pointer]}
        val order = RuneForeign.callback {abi = 0, result = RuneForeign.SInt32, arguments = [RuneForeign.Pointer, RuneForeign.Pointer],
                                          failure = RuneForeign.Default (RuneForeign.Signed 0),
                                          function = fn _ => (says (); RuneForeign.Signed 0)}
        val two = RuneForeign.allocate 0w2
        val () = RuneForeign.write (two, 0w0, "ba")
      in
        ignore (RuneForeign.invoke (qsort, [RuneForeign.Address (SOME two), RuneForeign.Unsigned 0w2, RuneForeign.Unsigned 0w1,
                                            RuneForeign.Address (SOME order)]))
      end);
      P.exit 0w0   (* (and no line of --count comes behind it) *)
    end,
  fn (hears, _) => print (if hears "its end\n" = big ^ "its end\n" then "whole\n" else "WRONG\n"))

(* one fiber's write waits for room when the library is opened *)
val () = child ("what was under way",
  fn () =>
    let
      val over = ref false
      val _ = Fiber.spawn (fn () => (TextIO.output (TextIO.stdOut, big); over := true))
      (* it waits, unless who reads has been quicker *)
      fun until () = if stat 10 > 0 orelse !over then () else (Fiber.yield (); until ())
      val () = until ()
      val (putchar, _) = stdio ()
    in puts putchar "C after it\n"; print "the program after C\n" end,
  fn (hears, _) =>
    let val got = hears "after C\n"
    in print (if got = big ^ "C after it\nthe program after C\n" then "whole and in order\n" else "WRONG: " ^ Int.toString (size got) ^ "\n") end)

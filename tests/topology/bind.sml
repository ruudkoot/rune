(* bind K: the hardware threads that threads of this program are held to, as the
   kernel says (tests/runner/topology.sml, bind; docs/runtime.md, Workers): the
   workers', once so many sets have been seen or a minute has gone; the first
   thread's before any spawn, and those of a fiber's own thread, of the child of a
   fork, of a program that a worker starts, and of one that a worker's thread starts
   itself, in a function that C calls back, which are held to nothing; and the last
   thread is held as before after it. *)
fun allowed file =
  let val f = TextIO.openIn file
      fun go () = case TextIO.inputLine f of
                    NONE => "none"
                  | SOME l => if String.isPrefix "Cpus_allowed_list:" l then List.last (String.tokens Char.isSpace l) else go ()
  in go () before TextIO.closeIn f end
fun mine () = allowed "/proc/thread-self/status"
fun upto n = List.tabulate (n, fn i => i)
fun insert (s : string, []) = [s] | insert (s, r :: rs) = if s = r then r :: rs else if s < r then s :: r :: rs else r :: insert (s, rs)
val before' = mine ()
val wanted = valOf (Int.fromString (hd (CommandLine.arguments ())))
fun fib k = if k < 2 then k else fib (k - 1) + fib (k - 2)
val until = Time.+ (Runtime.clock (), Time.fromSeconds 60)
fun look sets =
  let
    val n = 4 * Fiber.workers ()
    val saw = Array.array (n, "") and left = Atomic.new n and all : unit Fiber.wait = Fiber.wait ()
    fun one i () = (ignore (fib 18); Array.update (saw, i, mine ()); if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (all, ())) else ())
    val () = List.app (fn i => ignore (Fiber.spawn (one i))) (upto n)
    val () = Fiber.park all
    val sets = Array.foldl insert sets saw
  in if List.length sets >= wanted orelse Time.> (Runtime.clock (), until) then sets else look sets end
val sets = look []
val own = Fiber.bound (Fiber.Own, mine)
val child =
  let val {infd, outfd} = Posix.IO.pipe ()
  in
    case Posix.Process.fork () of
      NONE => (ignore (Posix.IO.writeVec (outfd, Word8VectorSlice.full (Byte.stringToBytes (mine ())))); Posix.Process.exit 0w0)
    | SOME pid => (ignore (Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])); Byte.bytesToString (Posix.IO.readVec (infd, 4096)))
  end
val program =
  let val name = OS.FileSys.tmpName ()
  in ignore (OS.Process.system ("cat /proc/self/status >" ^ name)); allowed name before OS.FileSys.remove name end
(* C's qsort of two calls it once. A build without the foreign functions has the program again *)
val (called, kept) =
  if not (RuneForeign.available ()) then (program, true)
  else
    let
      open RuneForeign
      val sort = prepare {symbol = symbol (openLibrary "libc.so.6", "qsort"), abi = 0, result = Void, arguments = [Pointer, UInt64, UInt64, Pointer]}
      val space = allocate 0w8
      val () = write (space, 0w0, "bbbbaaaa")
      val name = OS.FileSys.tmpName ()
      val kept = ref false
      fun starts () =
        let val was = mine () in ignore (OS.Process.system ("cat /proc/self/status >" ^ name)); kept := (mine () = was) end
      val back = callback {abi = 0, result = SInt32, arguments = [Pointer, Pointer], failure = Default (Signed 0), function = fn _ => (starts (); Signed 0)}
      val () = ignore (invoke (sort, [Address (SOME space), Unsigned 0w2, Unsigned 0w4, Address (SOME back)]))
    in (allowed name before OS.FileSys.remove name, !kept) end
val () = print (String.concatWith " " (["before", before', "own", own, "child", child, "program", program, "called", if kept then called else "lost", "workers"] @ sets) ^ "\n")

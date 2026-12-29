(* The program's end while other workers' fibers compute: they are left in the
   middle of that, and what the files' streams hold is written, with
   collections in between that find those fibers as they were left. The
   program is the child of a fork; it ends in order, or by an exception that
   nobody handles, and every file has all its lines then. *)
fun upto n = List.tabulate (n, fn i => i)
val files = 6 and times = 4
val dir = OS.FileSys.tmpName ()
val () = (OS.FileSys.remove dir; OS.FileSys.mkDir dir)
fun file k = dir ^ "/" ^ Int.toString k
fun line n = "line " ^ Int.toString n ^ "\n"
structure FS = Posix.FileSys
fun child ordered =
  let
    val begun = Atomic.new 0
    fun computes l = computes (if List.length l > 50 then [] else Int.toString (List.length l) :: l)
    val () = List.app (fn _ => ignore (Fiber.spawn (fn () => (ignore (Atomic.fetchAdd (begun, 1)); computes [])))) (upto files)
    fun until () = if Atomic.get begun = files then () else (Fiber.yield (); until ())
    val () = until ()
    (* (a line is no more than waits in the stream) *)
    fun writes k = let val f = TextIO.openOut (file k) in List.app (fn n => TextIO.output (f, line n)) (upto 3) end
  in
    List.app writes (upto files);
    if ordered then OS.Process.exit OS.Process.success
    else (Posix.IO.dup2 {old = FS.openf ("/dev/null", FS.O_WRONLY, FS.O.flags []), new = FS.stderr}; raise Fail "nobody handles this")
  end
fun whole k = let val f = TextIO.openIn (file k) in TextIO.inputAll f = String.concat (List.map line (upto 3)) before TextIO.closeIn f end
fun one i =
  case Posix.Process.fork () of
    NONE => child (i mod 2 = 0)
  | SOME pid =>
      let
        val (_, how) = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])
        val right = how = (if i mod 2 = 0 then Posix.Process.W_EXITED else Posix.Process.W_EXITSTATUS 0w1)
        val all = List.length (List.filter whole (upto files))
      in
        if right andalso all = files then true
        else (print ("WRONG: " ^ (if right then "" else "another status, ") ^ Int.toString all ^ " files whole\n"); false)
      end
val fine = List.length (List.filter one (upto times))
val () = List.app (fn k => OS.FileSys.remove (file k)) (upto files)
val () = OS.FileSys.rmDir dir
val () = print (Int.toString fine ^ " ends right of " ^ Int.toString times ^ "\n")

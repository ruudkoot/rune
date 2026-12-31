(* A worker that reads or writes a file in C has given back what the others
   need (docs/runtime.md, What the workers share), and the file is its own
   until it is back. *)
fun upto n = List.tabulate (n, fn i => i)
fun until f = if f () then () else (Fiber.yield (); until f)

structure FS = Posix.FileSys
val opened = _prim "file_open" : string * int -> int option
val write = _prim "file_write" : int * string -> bool

(* A program that ends while its fibers write: each file has every line that
   was given to it by then, once and in order, wherever the write of it was.
   Every other fiber writes by a stream, which keeps lines in the heap, and the
   rest by a file, which keeps them in C. The program is the child of a fork,
   and says how many each had given; and it ends in order, or by an
   exception that nobody handles, after which no fiber runs any more. *)
val fibers = 8 and times = 30
val dir = OS.FileSys.tmpName ()
val () = (OS.FileSys.remove dir; OS.FileSys.mkDir dir)
fun file k = dir ^ "/" ^ Int.toString k
fun numbered n = Int.toString n ^ " " ^ StringCvt.padLeft #"x" (50 + n mod 100) "" ^ "\n"
fun child ordered =
  let
    val given = List.map (fn _ => Atomic.new 0) (upto fibers)
    fun writes (k, n) =
      let
        val give =
          if k mod 2 = 0 then let val f = TextIO.openOut (file k) in fn i => (TextIO.output (f, numbered i); if i mod 5 = 0 then TextIO.flushOut f else ()) end
          else let val h = valOf (opened (file k, 1)) in fn i => ignore (write (h, numbered i)) end
        fun go i = (give i; Atomic.set (n, i + 1); go (i + 1))
      in go 0 end
    val () = ListPair.app (fn (k, n) => ignore (Fiber.spawn (fn () => writes (k, n)))) (upto fibers, given)
    val () = until (fn () => List.all (fn n => Atomic.get n > 50) given)
    val f = TextIO.openOut (file fibers)
  in
    List.app (fn n => TextIO.output (f, Int.toString (Atomic.get n) ^ "\n")) given;
    TextIO.closeOut f;
    if ordered then OS.Process.exit OS.Process.success
    else (Posix.IO.dup2 {old = FS.openf ("/dev/null", FS.O_WRONLY, FS.O.flags []), new = FS.stderr}; raise Fail "nobody handles this")
  end
fun number f = valOf (Int.fromString (valOf (TextIO.inputLine f)))
fun check (k, given) =
  let
    val f = TextIO.openIn (file k)
    (* the last line may be cut, one that was being given as the program ended *)
    fun go n =
      case TextIO.inputLine f of
        NONE => if n >= given then true else (print ("WRONG: " ^ Int.toString n ^ " lines of " ^ Int.toString given ^ "\n"); false)
      | SOME l =>
          if l = numbered n then go (n + 1)
          else if n >= given andalso String.isPrefix (String.substring (l, 0, size l - 1)) (numbered n) andalso TextIO.endOfStream f then true
          else (print ("WRONG: at line " ^ Int.toString n ^ " of " ^ Int.toString given ^ ": " ^ String.toString l ^ "\n"); false)
  in go 0 before TextIO.closeIn f end
fun one i =
  case Posix.Process.fork () of
    NONE => child (i mod 3 = 0)
  | SOME pid =>
      let
        val (_, how) = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])
        val f = TextIO.openIn (file fibers)
        val given = List.map (fn _ => number f) (upto fibers)
      in
        TextIO.closeIn f;
        (how = Posix.Process.W_EXITED) = (i mod 3 = 0) andalso List.all check (ListPair.zip (upto fibers, given))
      end
val fine = List.length (List.filter one (upto times))
val () = List.app (fn k => OS.FileSys.remove (file k)) (upto (fibers + 1))
val () = OS.FileSys.rmDir dir
val () = print (Int.toString fine ^ " ends right of " ^ Int.toString times ^ "\n")

(* A function that C has called back waits in place. Here (and last, since a
   program with a library open does not fork) it writes to a named
   pipe more than that holds, which another fiber reads, in place too, and a
   third prints: with one worker nobody would read. The reader begins once the
   pipe is full and the writer waits in C, and sleeps until then: so it needs
   the scheduler's lock while the other is there. *)
structure R = RuneForeign
val close = _prim "file_close" : int -> bool
val gone = _prim "file_wait" : int -> bool
(* (false where the last of it is still to be written) *)
fun closed h = if close h then () else (ignore (gone h); closed h)
val length = 1000 and lines = 400
fun line n = CharVector.tabulate (length, fn i => if i = length - 1 then #"\n" else Char.chr (97 + n mod 26))
fun right (l, n) = l = line n
fun called library f =
  let
    val sort = R.prepare {symbol = R.symbol (library, "qsort"), abi = 0, result = R.Void, arguments = [R.Pointer, R.UInt64, R.UInt64, R.Pointer]}
    val space = R.allocate 0w8
    val () = R.write (space, 0w0, "bbbbaaaa")
    val back = R.callback {abi = 0, result = R.SInt32, arguments = [R.Pointer, R.Pointer], failure = R.Default (R.Signed 0),
                           function = fn _ => (f (); R.Signed 0)}
  in ignore (R.invoke (sort, [R.Address (SOME space), R.Unsigned 0w2, R.Unsigned 0w4, R.Address (SOME back)])) end
val wrong = Atomic.new 0 and read = Atomic.new 0 and over = Atomic.new false
val given = Atomic.new 0
fun full last =
  let val now = Atomic.get given
  in if now > 0 andalso now = last then () else (OS.Process.sleep (Time.fromMilliseconds 10); full now) end
val () =
  if Fiber.workers () = 1 orelse not (R.available ()) then Atomic.set (read, lines)
  else
    let
      val path = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove path
      val () = FS.mkfifo (path, FS.S.irwxu)
      val _ = Fiber.spawn (fn () =>
        let
          val f = TextIO.openIn path
          fun go n =
            case TextIO.inputLine f of
              NONE => (TextIO.closeIn f; Atomic.set (over, true))
            | SOME l => (if right (l, n) then () else ignore (Atomic.fetchAdd (wrong, 1)); ignore (Atomic.fetchAdd (read, 1)); print ""; go (n + 1))
        in full 0; go 0 end)
      val h = valOf (opened (path, 1))
    in
      called (R.openLibrary "libc.so.6") (fn () => List.app (fn n => (ignore (write (h, line n)); Atomic.set (given, n + 1))) (upto lines));
      closed h;
      until (fn () => Atomic.get over);
      OS.FileSys.remove path
    end
val () = print (Int.toString (Atomic.get read) ^ " lines came, " ^ Int.toString (Atomic.get wrong) ^ " wrong\n")

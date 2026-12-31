(* The reads of files that the page cache lacks (docs/runtime.md, What fibers
   wait for outside): they give what a read in place gives, all the bytes that
   there are, each once; and where a ring brings them the other fibers run
   meanwhile. That is looked at where the system can be told to forget what it
   has cached (dd's nocache) *)
structure FS = Posix.FileSys
structure IO = Posix.IO
fun say s = print (s ^ "\n")
fun nap ms = OS.Process.sleep (Time.fromMilliseconds (Int.toLarge ms))
fun right b = if b then "right" else "WRONG"
fun begun f =
  let
    val said = Atomic.new NONE
    fun get () = case Atomic.get said of SOME s => s | NONE => (nap 1; get ())
  in (Fiber.spawn (fn () => Atomic.set (said, SOME (f () handle SML90.Interrupt => "cut"))), said, get) end
fun forget paths =
  OS.Process.isSuccess (OS.Process.system
    ("for f in " ^ String.concatWith " " paths ^ "; do dd of=$f oflag=nocache conv=notrunc,fdatasync count=0 2>/dev/null || exit 1; done"))
fun write (path, s) = let val f = TextIO.openOut path in TextIO.output (f, s); TextIO.closeOut f end
fun opened path = FS.openf (path, FS.O_RDONLY, FS.O.flags [])
fun part (fd, n) = Byte.bytesToString (IO.readVec (fd, n))
fun at fd = Position.toInt (IO.lseek (fd, 0, IO.SEEK_CUR))

val path = "diskreads.file"
(* five hundred lines of a thousand bytes, each with its number *)
val dots = CharVector.tabulate (990, fn _ => #".")
val text = String.concat (List.concat (List.tabulate (500, fn i => [StringCvt.padLeft #"0" 9 (Int.toString i), dots, "\n"])))
val () = write (path, text)
val drops = forget [path]

val () =
  let
    val fd = opened path
    fun go (k, ok) = case part (fd, 50000) of
        "" => ok andalso k = size text
      | s => go (k + size s, ok andalso size s = Int.min (50000, size text - k) andalso s = String.substring (text, k, size s))
  in say ("in parts: " ^ right (go (0, true))); IO.close fd end

(* the first page is cached, and what the system read ahead, and not the rest *)
val () =
  let
    val _ = forget [path]
    val fd = opened path
    val a = part (fd, 100)
    val _ = IO.lseek (fd, 0, IO.SEEK_SET)
    val b = part (fd, 400000)
    val c = part (fd, 400000)
  in say ("behind what is cached: " ^ right (a = String.substring (text, 0, 100) andalso a = String.substring (b, 0, 100) andalso b ^ c = text andalso size b = 400000)); IO.close fd end

(* Whether these are the pieces of the file, each once. The number behind the
   first end of a line says where a piece is from. One that is too short to hold
   a number, since it ends with what was cached, has to fill a gap *)
fun from s =
  let val i = Substring.size (#1 (Substring.position "\n" (Substring.full s))) + 1
  in if i + 9 > size s then NONE else SOME (1000 * valOf (Int.fromString (String.substring (s, i, 9))) - i) end
fun whole pieces =
  let
    val (known, short) = List.foldl (fn (s, (known, short)) => case from s of SOME k => ((k, s) :: known, short) | NONE => (known, s :: short)) ([], []) pieces
    fun is (at, s) = at + size s <= size text andalso s = String.substring (text, at, size s)
    fun next (at, known, short) = if at = size text then null known andalso null short else
      case List.partition (fn (k, _) => k = at) known of
        ([(_, s)], rest) => is (at, s) andalso next (at + size s, rest, short)
      | ([], _) => gap (at, known, [], short)
      | _ => false
    and gap (_, _, _, []) = false
      | gap (at, known, past, s :: more) =
          is (at, s) andalso next (at + size s, known, List.revAppend (past, more)) orelse gap (at, known, s :: past, more)
  in next (0, known, short) end
(* two by one descriptor: each part is one piece of the file, no byte is in
   two, and none is left out. (A part is shorter where the other one read before
   the rest of it was there.) First none of it is cached, and then all of it but
   a page here and there, so that many a part has some of its bytes at once and
   the others later, while the other one reads *)
fun holed () = forget [path] andalso OS.Process.isSuccess (OS.Process.system
  ("cat " ^ path ^ " > /dev/null; for i in 1 2 3 4 5 6 7 8 9 10 11; do dd if=" ^ path ^ " of=/dev/null iflag=nocache bs=4096 count=1 skip=${i}0 2>/dev/null; done"))
fun two (n, prepare) =
  let
    val _ = prepare ()
    val fd = opened path
    val got = Atomic.new []
    fun put s = let val t = Atomic.ticket got in if Atomic.compareAndSet (got, t, s :: Atomic.value t) then () else put s end
    fun parts () = case part (fd, n) of "" => "" | s => (put s; parts ())
    val two = List.tabulate (2, fn _ => begun parts)
    val () = List.app (fn (_, _, get) => ignore (get ())) two
  in right (whole (Atomic.get got)) before IO.close fd end
val () = say ("two readers: " ^ two (20000, fn () => forget [path]) ^ ", " ^ two (9001, holed))

(* the descriptor is moved while a fiber that has the first bytes waits for the
   rest: it gives those, and nothing of the other place. (Where it had not yet
   begun it reads there alone) *)
val () =
  let
    val _ = holed ()
    val fd = opened path
    val (_, _, get) = begun (fn () => part (fd, 60000))
    val () = Fiber.yield ()
    val _ = IO.lseek (fd, 200000, IO.SEEK_SET)
    val s = get ()
  in say ("moved meanwhile: " ^ right ((s = String.substring (text, 0, size s) andalso size s >= 40960 andalso at fd = 200000) orelse s = String.substring (text, 200000, 60000))); IO.close fd end

val () =
  let
    val _ = forget [path]
    val f = TextIO.openIn path
    val all = TextIO.inputAll f
    val () = TextIO.closeIn f
    val _ = forget [path]
    val f = BinIO.openIn path
    fun go got = let val v = BinIO.inputN (f, 30001) in if Word8Vector.length v = 0 then String.concat (List.rev got) else go (Byte.bytesToString v :: got) end
    val parts = go []
    val () = BinIO.closeIn f
    val _ = forget [path]
    val f = TextIO.openIn path
    fun lines n = case TextIO.inputLine f of NONE => n | SOME s => lines (if size s = 1000 then n + 1 else ~1000000)
    val two = List.tabulate (2, fn _ => begun (fn () => Int.toString (lines 0)))
    val n = List.foldl (fn ((_, _, get), n) => valOf (Int.fromString (get ())) + n) 0 two
    val () = TextIO.closeIn f
  in say ("streams: " ^ right (all = text) ^ ", " ^ right (parts = text) ^ ", " ^ right (n = 500)) end

(* interrupted it has all or nothing, and the descriptor says which *)
val () =
  let
    val _ = forget [path]
    val fd = opened path
    val (f, _, get) = begun (fn () => (if part (fd, size text) = text then "all" else "WRONG"))
    val () = Fiber.interrupt f
    val s = get ()
  in say ("interrupted: " ^ right (at fd = (if s = "cut" then 0 else if s = "all" then size text else ~1))); IO.close fd end
val () =
  let
    val _ = forget [path]
    val fd = opened path
    val (_, _, get) = begun (fn () => (if part (fd, size text) = text then "right" else "WRONG") handle OS.SysErr (_, e) => right (e = SOME Posix.Error.badf))
    val () = IO.close fd
  in say ("closed: " ^ get ()) end

(* A fiber goes through some files that are on the disk alone, and the other
   one counts its turns. In place it has at most one between two of them *)
val files = List.tabulate (12, fn i => "diskreads." ^ Int.toString i)
val () = List.app (fn p => write (p, String.substring (text, 0, 20000))) files
fun beside f =
  let
    val (_, said, _) = begun (fn () => (List.app f files; ""))
    fun turns n = if Option.isSome (Atomic.get said) then n else (Fiber.yield (); turns (n + 1))
  in turns 0 > 3 * length files end
fun first s = case String.tokens Char.isSpace s of x :: _ => x | [] => ""
fun output cmd = (ignore (OS.Process.system (cmd ^ " > diskreads.said 2>/dev/null")); let val f = TextIO.openIn "diskreads.said" val s = TextIO.inputAll f in TextIO.closeIn f; s end)
fun file p = let val f = TextIO.openIn p val s = TextIO.inputAll f in TextIO.closeIn f; s end handle _ => ""
val fixed = String.isSubstring "--slice" (file "/proc/self/cmdline") orelse String.isSubstring "--slice" (Option.getOpt (OS.Process.getEnv "RUNEVM_OPTIONS", ""))
val disk = drops andalso not (List.exists (fn t => t = first (output "stat -f -c %T .")) ["", "tmpfs", "ramfs", "v9fs"])
fun has what =
  let
    val d = FS.opendir "/proc/self/fd"
    fun go found = case FS.readdir d of NONE => found | SOME n => go (found orelse (FS.readlink ("/proc/self/fd/" ^ n) = "anon_inode:[" ^ what ^ "]" handle OS.SysErr _ => false))
  in go false before FS.closedir d end handle OS.SysErr _ => false
val ring = has "io_uring"
fun if' (known, f) = not known orelse f ()
val () = say ("others run beside a read of a descriptor: "
              ^ right (if' (forget files andalso ring andalso disk andalso not fixed, fn () => beside (fn p => let val fd = opened p in ignore (part (fd, 20000)); IO.close fd end))))
val () = say ("and of a stream: "
              ^ right (if' (forget files andalso ring andalso disk andalso not fixed, fn () => beside (fn p => let val f = TextIO.openIn p in ignore (TextIO.input1 f); TextIO.closeIn f end))))
val () = List.app OS.FileSys.remove (path :: "diskreads.said" :: files)

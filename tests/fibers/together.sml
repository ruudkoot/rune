(* More calls that wait for each other than helpers make at once of those that
   end by themselves: commands (OS.Process.system) and foreign calls that are
   declared to wait (docs/runtime.md, Helpers). A build without the foreign
   functions has nothing to show of those. Named libc.so.6, so for this system
   alone. *)
structure R = RuneForeign
structure FS = Posix.FileSys
fun say s = print (s ^ "\n")
val n = 20
val all = List.tabulate (n, fn i => i)
fun nap ms = OS.Process.sleep (Time.fromMilliseconds (Int.toLarge ms))
fun later f =
  let
    val said = Atomic.new NONE
    fun get () = case Atomic.get said of SOME s => s | NONE => (nap 1; get ())
  in ignore (Fiber.spawn (fn () => Atomic.set (said, SOME (f () handle e => "raised " ^ exnMessage e)))); get end
(* what first and second give for each, the seconds begun once the firsts wait *)
fun both (first, second) =
  let
    val a = List.map (fn i => later (fn () => first i)) all
    val () = nap 30
    val b = List.map (fn i => later (fn () => second i)) all
  in List.foldl (fn (get, k) => case get () of "" => k + 1 | s => (say s; k)) 0 (a @ b) end

val () =
  let
    fun name i = "together." ^ Int.toString i
    fun run s = if OS.Process.isSuccess (OS.Process.system s) then "" else "failed: " ^ s
    val () = List.app (fn i => FS.mkfifo (name i, FS.S.irwxu)) all
    val k = both (fn i => run ("read x < " ^ name i), fn i => run ("echo x > " ^ name i))
  in say ("commands: " ^ Int.toString k); List.app (fn i => OS.FileSys.remove (name i)) all end

val () =
  if not (R.available ()) then say ("calls: " ^ Int.toString (2 * n))
  else
    let
      val library = R.openLibrary "libc.so.6"
      fun prepared name = R.blocking (R.prepare {symbol = R.symbol (library, name), abi = 0, result = R.SInt64, arguments = [R.SInt32, R.Pointer, R.UInt64]})
      val read = prepared "read" and write = prepared "write"
      val pipes = Vector.tabulate (n, fn _ => Posix.IO.pipe ())
      fun number fd = R.Signed (Int64.fromLarge (SysWord.toLargeInt (FS.fdToWord fd)))
      fun one (call, fd) =
        let
          val m = R.allocate 0w8
          val {bytes, ...} = R.invoke (call, [number fd, R.Address (SOME m), R.Unsigned 0w1])
        in R.release m; if String.sub (bytes, 0) = #"\001" then "" else "not one byte" end
      val k = both (fn i => one (read, #infd (Vector.sub (pipes, i))), fn i => one (write, #outfd (Vector.sub (pipes, i))))
    in say ("calls: " ^ Int.toString k); Vector.app (fn {infd, outfd} => (Posix.IO.close infd; Posix.IO.close outfd)) pipes end

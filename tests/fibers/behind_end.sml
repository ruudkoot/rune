(* A program with fibers behind the end of another (lib/basis/runeexit.sml,
   ended), as one that has loaded the units of another (Runtime.load) goes on
   behind the epilogue of those: its end is as every program's. Each case is a
   child of its own. *)
structure IO = Posix.IO
structure FS = Posix.FileSys
structure P = Posix.Process
val stat = _prim "fiber_stat" : int -> int
val under_way = 10
fun drain () = if stat 1 > 0 then (Fiber.yield (); drain ()) else ()
fun again (s, n) = if size s >= n then String.substring (s, 0, n) else again (s ^ s, n)
val big = again ("0123456789abcdef", 300000)
fun say s = print (s ^ "\n")
fun times (0, _) = () | times (n, f) = (f (); times (n - 1, f))
fun leaves n = (Unix.exit n : unit) handle e => say ("raised " ^ exnName e)
fun action s = OS.Process.atExit (fn () => say s)

(* a write to a pipe of the program's own under way, and a fiber that reads
   it, saying so once that is more than the pipe leaves room for *)
fun written name =
  let
    val already = stat under_way
    val {infd, outfd} = IO.pipe ()
    val out = TextIO.openOut ("/dev/fd/" ^ SysWord.fmt StringCvt.DEC (FS.fdToWord outfd))
    fun reads n =
      let val got = Word8Vector.length (IO.readVec (infd, 60000))
      in if n < 150000 andalso n + got >= 150000 then say (name ^ " is read") else (); if got = 0 then () else reads (n + got) end
    val go : unit Fiber.wait ref = ref (Fiber.wait ())
    val _ = Fiber.spawn (fn () => TextIO.output (out, big))
    val _ = Fiber.spawn (fn () => (go := Fiber.wait (); Fiber.park (!go); reads 0))
    val () = drain ()
    val () = if stat under_way = already + 1 then () else P.exit 0w9
  in ignore (Fiber.unpark (!go, ())) end

val cases : (string * (unit -> unit)) list =
  [("each waits for its own", fn () =>
      (action "an action"; written "the first"; RuneExit.ended (); drain (); action "another"; written "the second"; leaves 0w3)),
   (* its action gives way, and who exits meanwhile waits for the end *)
   ("two exit behind", fn () =>
      let val begun = ref false
      in
        action "an action"; RuneExit.ended ();
        OS.Process.atExit (fn () => (say "another"; begun := true; times (5, Fiber.yield); say "its end"));
        ignore (Fiber.spawn (fn () => leaves 0w3));
        while not (!begun) do Fiber.yield ();
        leaves 0w4
      end),
   ("by its last declaration", fn () =>
      (action "an action"; RuneExit.ended (); action "another"; ignore (Fiber.spawn (fn () => (Fiber.yield (); say "a fiber"))); drain ())),
   (* the actions that are left run too *)
   ("an exit in an action of the first", fn () =>
      (action "one before it"; OS.Process.atExit (fn () => (say "an action"; leaves 0w3)); written "what it wrote"; RuneExit.ended (); say "WRONG")),
   (* the fiber that was at that end is not out of the others' reach *)
   ("interrupted behind", fn () =>
      let
        val me = Fiber.self ()
        val () = (written "the first"; RuneExit.ended (); drain ())
        val _ = Fiber.spawn (fn () => Fiber.interrupt me)
      in (Fiber.park (Fiber.wait () : unit Fiber.wait); say "WRONG") handle SML90.Interrupt => say "interrupted"; leaves 0w3 end)]

fun run [] = ()
  | run ((name, leave) :: rest) =
      let val {infd, outfd} = IO.pipe ()
      in
        case P.fork () of
          NONE => (IO.close infd; IO.dup2 {old = outfd, new = FS.stdout}; IO.close outfd; leave ())
        | SOME p =>
            let
              val () = IO.close outfd
              fun all got = case Byte.bytesToString (IO.readVec (infd, 60000)) of "" => got | s => all (got ^ s)
              val got = all ""
              val () = IO.close infd
              val status = case #2 (P.waitpid (P.W_CHILD p, [])) of P.W_EXITED => "0" | P.W_EXITSTATUS w => Word8.toString w | _ => "WRONG"
            in say (name ^ ": " ^ status ^ String.concat (List.map (fn s => ", " ^ s) (String.tokens (fn c => c = #"\n") got))); run rest end
      end
val () = run cases

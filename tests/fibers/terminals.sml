(* What waits for a terminal keeps no worker (docs/runtime.md, What fibers wait
   for outside): until its output is out, for who writes to it, and for a key.
   The terminal is a child's, which says its name; the child writes more to it
   than it takes, so that it waits in its write until this program reads. A
   minute later it is gone, whatever this program does: nothing else would end a
   setting of the terminal that waits for it. *)
exception Cut
structure IO = Posix.IO
structure FS = Posix.FileSys
structure TTY = Posix.TTY
structure TC = TTY.TC
fun say s = print (s ^ "\n")
fun why f = (f ()) handle OS.SysErr (_, SOME e) => "error " ^ OS.errorName e | OS.SysErr (_, NONE) => "an error" | Cut => "cut"
fun nap ms = OS.Process.sleep (Time.fromMilliseconds (Int.toLarge ms))
(* f in a fiber of its own: that, and what it gave, which is waited for *)
fun begun f =
  let
    val said = Atomic.new NONE
    fun get () = case Atomic.get said of SOME s => s | NONE => (nap 1; get ())
  in ((_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (fn () => Atomic.set (said, SOME (why f)), Fail "blocked"), said, get) end
val interrupt = _prim "fiber_interrupt" : unit ref * exn -> unit
fun number fd = SysWord.toInt (FS.fdToWord fd)
fun descriptor n = FS.wordToFD (SysWord.fromInt n)
fun read (fd, n) = Byte.bytesToString (IO.readVec (fd, n))
fun write (fd, s) = ignore (IO.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes s)))
fun ready (fd, ms) =
  not (null (OS.IO.poll ([OS.IO.pollIn (valOf (OS.IO.pollDesc (FS.fdToIOD fd)))], SOME (Time.fromMilliseconds (Int.toLarge ms)))))
val errno = _prim "sys_errno" : unit -> int
fun failed () = raise RuneError.lastError ()
val enter' = _prim "term_enter" : int * int * string * int -> int
val leave' = _prim "term_leave" : unit -> int
val read' = _prim "term_read" : int * int * int -> string option
val resizes = _prim "term_resizes" : unit -> int

(* four hundred lines of a hundred bytes, several times what a terminal takes *)
val much = "yes " ^ CharVector.tabulate (99, fn _ => #"y") ^ " | head -c 40000"
val pty = Pty.spawn {program = "/bin/sh", args = ["sh", "-c", "(sleep 60; kill -9 0) & stty -echo; tty; while read x && [ $x = go ]; do " ^ much ^ "; done; echo over; exec sleep 1000"],
                     env = NONE, dir = NONE, columns = 80, rows = 24}
val screen = descriptor (Pty.input pty) and keys = descriptor (Pty.output pty)
fun line s = case read (screen, 1) of "\n" => s | "\r" => line s | c => line (s ^ c)
val tty = FS.openf (line "", FS.O_RDWR, FS.O.noctty)
val t = number tty
(* the lines that the child writes, once it is told to; and the letters of whatever else is written.
   (Few objects: each may be a collection, and a minute is what there is) *)
fun count (s, c) =
  let fun go (0, n) = n | go (i, n) = go (i - 1, if String.sub (s, i - 1) = c then n + 1 else n) in go (size s, 0) end
fun lines (0, other) = other
  | lines (n, other) =
      let val s = read (screen, 4096)
          val ends = count (s, #"\n")
          val rest = if List.foldl (fn (c, n) => count (s, c) + n) ends [#"y", #"\r", #"\^Q"] = size s then ""   (* ^Q: TC.ion's *)
                     else String.translate (fn #"y" => "" | c => if Char.isAlpha c then str c else "") s
      in lines (n - ends, other ^ rest) end
val all = 400
fun turns 0 = () | turns n = (nap 1; turns (n - 1))
(* The child waits in its write once the terminal takes nothing more, and one
   that starts the flow waits for it: a fiber that does. The child has begun to
   write once there is something to read, however late it is *)
fun flowing () =
  let val () = if ready (screen, 30000) then () else say "WRONG: the child writes nothing"
      val (fiber, said, get) = begun (fn () => (TC.flow (tty, TC.ion); "flowed"))
  in nap 20; case Atomic.get said of NONE => (fiber, get) | SOME _ => flowing () end
fun cut (f, said) = (interrupt (f, Cut); said ())

(* another's write *)
val () =
  let
    val () = write (keys, "go\n")
    val (_, flowed) = flowing ()
    val s = cut (flowing ())
    val () = turns 5
    val _ = lines (all, "")
  in say ("another's write: " ^ flowed () ^ ", " ^ s) end
(* The settings wait for this program's output, which is out, and not for that *)
val () =
  let
    val () = write (keys, "go\n")
    val _ = cut (flowing ())
    val s = why (fn () => (TC.setattr (tty, TC.sadrain, TC.getattr tty); "set"))
    val _ = lines (all, "")
  in say ("set while another writes: " ^ s) end

(* The output that takes the program's modes back waits for that as well. An
   interrupt puts the terminal back at once, without it. Where the child was
   slow and wrote nothing at that moment there was nothing to wait for, and it
   is all done again, twenty times at most *)
fun canonical () = if TTY.L.anySet (TTY.L.icanon, TTY.getlflag (TC.getattr tty)) then "lines" else "keys"
fun entered (undo, f) = if enter' (t, t, undo, 0) = 0 then f () before ignore (leave' ()) else failed ()
fun gone 0 = "" | gone n = let val s = read (screen, n) in s ^ gone (n - size s) end
fun leaving n =
  let
    val () = if enter' (t, t, "undone", 0) = 0 then () else failed ()
    val was = canonical ()
    val () = write (keys, "go\n")
    val _ = cut (flowing ())
    val (f, _, said) = begun (fn () => if leave' () = 0 then "left" else failed ())
    val () = turns 5
    val s = cut (f, said)
    val now = canonical ()
    val other = lines (all, "")
  in
    if s = "left" andalso n > 1 then (ignore (gone (size "undone" - size other)); leaving (n - 1))
    else say ("left while another writes: " ^ was ^ ", " ^ s ^ ", " ^ now ^ other ^ ", " ^ Int.toString (leave' ()))
  end
val () = leaving 20
val () = (write (keys, "stop\n"); case line "" of "over" => () | s => say ("WRONG: " ^ s))
val () =
  let val was = entered ("undone", canonical) val undone = gone 6
  in say ("left: " ^ was ^ ", " ^ canonical () ^ ", " ^ undone) end

(* the input stays, or goes *)
val () =
  let
    fun typed (s, action) =
      (write (keys, s); if ready (tty, 10000) then () else say "WRONG: no input"; TC.setattr (tty, action, TC.getattr tty);
       if ready (tty, 0) then read (tty, 10) else "nothing\n")
  in print ("drained: " ^ typed ("kept\n", TC.sadrain)); print ("flushed: " ^ typed ("gone\n", TC.saflush)) end
val () = say ("all of it: " ^ why (fn () => (TC.drain tty; TC.sendbreak (tty, 0); "out")))
val () = say ("no terminal: " ^ why (fn () => (TC.drain (#infd (IO.pipe ())); "out")))

(* keys *)
fun key ms = case read' (t, 100, ms) of SOME s => "\"" ^ s ^ "\"" | NONE => if errno () = 0 then "the end" else failed ()
val () = entered ("", fn () =>
  let
    val (_, said, get) = begun (fn () => key ~1)
    val () = turns 5
    val early = Option.isSome (Atomic.get said)
    val () = write (keys, "k")
    val s = get ()
    val late = key 5
    val (f, _, get) = begun (fn () => key ~1)
    val () = turns 5
    val () = interrupt (f, Cut)
  in say ("keys: " ^ s ^ (if early then " WRONG" else "") ^ ", " ^ late ^ ", " ^ get ()) end)
(* another size of the window: what waits for a key is told, and once *)
val () = entered ("", fn () =>
  let
    val n = resizes ()
    val (_, said, get) = begun (fn () => key ~1)
    val () = turns 5
    val early = Option.isSome (Atomic.get said)
    val () = Posix.Process.kill (Posix.Process.K_PROC (Posix.ProcEnv.getpid ()), Posix.Signal.fromWord 0w28)
    val s = get ()
    val (_, _, get) = begun (fn () => key ~1)
    val () = turns 5
    val () = write (keys, "k")
  in say ("resized: " ^ s ^ (if early then " WRONG" else "") ^ ", " ^ Int.toString (resizes () - n) ^ ", " ^ get ()) end)
(* its descriptor closed by another fiber *)
val () =
  let
    val (_, _, get) = begun (fn () => key ~1)
    val () = turns 5
  in IO.close tty; say ("closed: " ^ get ()) end
val () = (Pty.close pty; ignore (Subprocess.wait (SOME (Pty.process pty))))

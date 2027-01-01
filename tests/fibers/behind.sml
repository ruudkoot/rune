(* A print that leaves the standard output more than a buffer behind waits at
   its fiber's next poll, whatever that is (runtime/fiber.c, fiber_asked): the
   standard output is a pipe that is full. A writer counts its steps between
   its prints, and where it stands when it waits is the same on every engine
   and at every slice; what it printed goes out once and in order, though it
   is interrupted there. *)
exception Blocked and Cut
(* the primitive, which the programs of the other languages use *)
val print = _prim "print" : string -> unit
val spawn = fn f => (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
val interrupt = fn f => (_prim "fiber_interrupt" : unit ref * exn -> unit) (f, Cut)
val mask = _prim "rt_interrupt_mask" : bool -> bool
val stat = _prim "fiber_stat" : int -> int
val wait : unit -> unit ref = _prim "fiber_wait" : unit -> unit ref
fun park w = (_prim "fiber_wait_park" : unit ref * (exn * exn) -> unit) (w, (Blocked, Blocked))
val unpark = _prim "fiber_wait_unpark" : unit ref * unit -> bool
(* until every other fiber waits or is over *)
fun drain () = if stat 1 > 0 then (yield (); drain ()) else ()

structure IO = Posix.IO
val {infd, outfd} = IO.pipe ()
val own = IO.dup Posix.FileSys.stdout
fun bytes s = Word8VectorSlice.full (Byte.stringToBytes s)
(* (by few allocations, at each of which a run under stress collects) *)
fun again (s, n) = if size s >= n then String.substring (s, 0, n) else again (s ^ s, n)
val page = bytes (again (".", 4096))
(* the pipe as full as it gets: with how many bytes *)
fun fill () =
  let
    fun all (v, n) = case SOME (IO.writeVec (outfd, v)) handle OS.SysErr _ => NONE of SOME k => all (v, n + k) | NONE => n
    val () = IO.setfl (outfd, IO.O.nonblock)
    val n = all (bytes ".", all (page, 0))
  in IO.setfl (outfd, IO.O.flags []); n end
fun taken () = Byte.bytesToString (IO.readVec (infd, 1048576))

val zeros = again ("0", 497)
fun line i = (if i < 10 then zeros ^ "0" else zeros) ^ Int.toString i ^ "\n"
val step = ref 0 and given = ref 0 and said = ref ""
fun steps 0 = () | steps k = (step := !step + 1; steps (k - 1))
fun write (n, between) =
  let fun go i = if i = n then () else (given := i + 1; print (line i); between i; go (i + 1))
  in go 0 end
fun loop i = let val k = ref (i mod 4 + 1) in while !k > 0 do (step := !step + 1; k := !k - 1) end

fun one (name, first, during, writer) =
  let
    val filled = fill ()
    val () = (step := 0; given := 0; said := "ended"; IO.dup2 {old = outfd, new = Posix.FileSys.stdout})
    val over = wait ()
    val f = spawn (fn () => (writer () handle Cut => said := "cut"; ignore (unpark (over, ()))))
    val () = first f
    val () = drain ()
    val waits = Int.toString (!step) ^ " steps, " ^ Int.toString (!given) ^ " lines"
    val () = during f
    (* (what is over outside comes when it comes: nothing runs until then. Where
       the pipe holds less than what the writer waits for, which is every line
       but the last, it is read until that is through) *)
    val wanted = filled + 500 * (!given - 1)
    fun through got = if filled >= 10000 orelse size got >= wanted then got else through (got ^ taken ())
    val got = through (taken ())
    val () = park over
    val () = TextIO.flushOut TextIO.stdOut
    val () = IO.dup2 {old = own, new = Posix.FileSys.stdout}
    (* (something is there: what it reads then is not the end) *)
    val () = ignore (IO.writeVec (outfd, bytes "."))
    val text = String.extract (got ^ taken (), filled, NONE)
    val whole = text = String.concat (List.tabulate (!given, line)) ^ "."
  in
    print (name ^ ": waits after " ^ waits ^ "; " ^ !said ^ " after " ^ Int.toString (!given) ^ ", "
           ^ (if whole then "whole" else "NOT WHOLE, " ^ Int.toString (size text) ^ " bytes") ^ "\n");
    TextIO.flushOut TextIO.stdOut
  end
fun nothing _ = ()

val () = one ("at a call", nothing, nothing, fn () => write (18, fn _ => steps 3))
val () = one ("at a jump back", nothing, nothing, fn () => write (18, loop))
val () = one ("after a yield", nothing, nothing, fn () => write (18, fn i => (yield (); loop i)))
val () = one ("masked", nothing, nothing, fn () => ignore (let val m = mask true in write (18, fn _ => steps 3); mask m end))
val () = one ("interrupted", nothing, interrupt, fn () => write (18, fn _ => steps 3))
val () = one ("interrupted before", interrupt, nothing, fn () => write (18, fn _ => steps 3))
(* a primitive that failed before the print says why after the wait, though
   another has failed since *)
val errno = _prim "sys_errno" : unit -> int
val close = _prim "posix_close" : int -> int
val rmdir = _prim "os_rmdir" : string -> int
val () = one ("why one failed", nothing, fn _ => ignore (rmdir "no such directory"),
              fn () =>
                let
                  val wrong = ref 0
                  fun go i =
                    if i = 18 then said := Int.toString (!wrong) ^ " wrong" else
                    (given := i + 1; ignore (close 1000000); print (line i); steps 3;
                     if errno () = 9 then () else wrong := !wrong + 1; go (i + 1))
                in go 0 end)
val () = one ("and goes on", nothing, interrupt, fn () => write (18, fn _ => steps 3) handle Cut => (steps 100; print (line (!given)); given := !given + 1))
val () = one ("masked and interrupted", nothing, interrupt,
              fn () => (let val m = mask true in write (18, fn _ => steps 3); ignore (mask m) end; steps 5; yield (); print "NOT CUT"))

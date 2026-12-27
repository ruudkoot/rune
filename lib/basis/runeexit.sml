(* What a program does when it ends: the actions of OS.Process.atExit, and
   the flushing of the streams that hold output, run by the epilogue that
   every program is compiled with, and by OS.Process.exit and Unix.exit. *)
(* OS.Process.status: abstract, as the specification has it. It is an int: 0
   is success, 1 to 255 what the process exited with, 256 and the signal that
   ended it, 512 and the one that stopped it. *)
structure RuneStatus :>
sig
  eqtype status
  val toInt : status -> int
  val fromInt : int -> status
end =
struct
  type status = int
  fun toInt (s : status) = s
  fun fromInt (s : int) : status = s
end

(* The cells here are of the whole program. `run`, `atExit`, `hold` and
   `flushAll` read one and write it with no poll between, a call or a jump
   back, and a fiber's turn ends at a poll alone: on one worker no other
   fiber comes between. Workers that run at once need one atomic step there
   (docs/plans/concurrent-runtime/concurrent-runtime.md, D51 and M16), and
   `release`, which goes through the list by calls, needs it with one. *)
structure RuneExit =
struct
  (* How far the end of the program has come: whether a fiber has begun it
     (`run`), and which, once it is in what it calls for that. *)
  datatype ending = NotYet | Begun | By of unit ref
  val ending = ref NotYet
  val self = _prim "fiber_self" : unit -> unit ref
  fun called f = (ending := By (self ()); f () handle _ => ())

  val actions : (unit -> unit) list ref = ref []

  (* "Calls in f to atExit are ignored": once the actions run, none is added. *)
  fun atExit f = case !ending of NotYet => actions := f :: !actions | _ => ()

  (* "exit ... flushes and closes all I/O streams opened using the Library":
     a stream over a writer of the program's own keeps its output until it
     flushes, and is here while it holds some (what a stream on a file holds
     the VM knows of and writes: RuneFile.buffer). *)
  val holding : (int * (unit -> unit)) list ref = ref []
  val next = ref 0
  fun flushAll () =
    case !holding of
      [] => ()
    | (_, f) :: rest => (holding := rest; called f; flushAll ())
  (* An uncaught exception ends the program without the epilogue, its actions
     not run; its streams are flushed all the same, by what the VM is given
     when the first has something to flush. *)
  val atUncaught = _prim "rt_uncaught" : (unit -> unit) -> unit
  val told = ref false
  fun hold flush =
    let val id = !next
    in
      if !told then () else (told := true; atUncaught (fn () => flushAll ()));
      next := id + 1; holding := (id, flush) :: !holding; id
    end
  fun release id =
    let fun drop [] = [] | drop ((k, f) :: rest) = if k = id then rest else (k, f) :: drop rest
    in holding := drop (!holding) end

  (* A fiber that asks for the end while another is at it -- by `exit`, or the
     first by its return -- waits until that has come, whatever interrupts it.
     In a function that foreign code called back no fiber can wait: the end is
     at once. *)
  fun waits () =
    let
      val w = (_prim "fiber_wait" : unit -> unit ref) ()
      val again = ((_prim "fiber_wait_park" : unit ref * (exn * exn) -> unit) (w, (Option, Option)); true)
                  handle Option => false | _ => true
    in if again then waits () else () end

  (* In the child of a fork, where the fiber that asked for it is alone: what
     another left of the actions is for the child's own end. *)
  fun forked () =
    case !ending of
      NotYet => ()
    | By f => if f = self () then () else ending := NotYet
    | Begun => ending := NotYet

  (* "The actions are executed in the reverse order of registration", and an
     action that raises an exception, or registers another, is ignored. They
     are run once, by the fiber that asks for the end first. An action that
     asks for it too has it at once, the rest of the actions left. *)
  fun run () =
    case !ending of
      NotYet =>
        (ending := Begun;
         let
           fun go () =
             case !actions of
               [] => ()
             | f :: rest => (actions := rest; called f; go ())
         in go (); flushAll () end)
    | Begun => waits ()
    | By f => if f = self () then () else waits ()
end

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

(* The cells here are of the whole program, and any fiber may add to what is
   done at its end, or ask for that: each changes a list, the count and who
   ends the program in one step (RuneLock.change), since a turn may end at a
   call between the look and the change, and another worker's fiber looks at
   any time. `told` is no more than a way to do a thing once that may be done
   twice; `masked` and `ending` are changed by the fiber alone that is at the
   end, which has taken it in one step. *)
structure RuneExit =
struct
  (* How far the end of the program has come: whether a fiber has begun it
     (`run`), and which, once it is in what it calls for that. *)
  datatype ending = NotYet | Begun | By of unit ref
  val ending = ref NotYet
  val self = _prim "fiber_self" : unit -> unit ref

  (* No interrupt takes a fiber out of the end that it has begun, which would
     leave the program without one: from then on it is masked, but in what it
     calls. That has the mask which the program had, and an interrupt raised
     there ends that alone. *)
  val mask = _prim "rt_interrupt_mask" : bool -> bool
  val masked = ref true
  fun called f = (ending := By (self ()); (ignore (mask (!masked)); f ()) handle _ => (); ignore (mask true))

  val actions : (unit -> unit) list ref = ref []

  (* "Calls in f to atExit are ignored": once the actions run, none is added. *)
  fun atExit f = case !ending of NotYet => RuneLock.change (actions, fn fs => (f :: fs, ())) | _ => ()
  (* the first of what a list holds, taken from it *)
  fun first r = RuneLock.change (r, fn [] => ([], NONE) | x :: rest => (rest, SOME x))

  (* "exit ... flushes and closes all I/O streams opened using the Library":
     a stream over a writer of the program's own keeps its output until it
     flushes, and is here while it holds some (what a stream on a file holds
     the VM knows of and writes: RuneFile.buffer). *)
  val holding : (int * (unit -> unit)) list ref = ref []
  val next = ref 0
  fun flushAll () =
    case first holding of
      NONE => ()
    | SOME (_, f) => (called f; flushAll ())
  (* An uncaught exception ends the program without the epilogue, its actions
     not run; its streams are flushed all the same, by what the VM is given
     when the first has something to flush. *)
  val atUncaught = _prim "rt_uncaught" : (unit -> unit) -> unit
  val told = ref false
  fun hold flush =
    let val id = RuneLock.change (next, fn n => (n + 1, n))
    in
      (* (said after it is so, and by two fibers at once twice) *)
      if !told then () else (atUncaught (fn () => flushAll ()); told := true);
      RuneLock.change (holding, fn hs => ((id, flush) :: hs, id))
    end
  fun release id =
    let fun drop [] = [] | drop ((k, f) :: rest) = if k = id then rest else (k, f) :: drop rest
    in RuneLock.change (holding, fn hs => (drop hs, ())) end

  (* A fiber that asks for the end while another is at it -- by `exit`, or the
     first by its return -- waits until that has come, masked too. In a
     function that foreign code called back no fiber can wait: the end is at
     once. *)
  fun waits () =
    let
      val w = (_prim "fiber_wait" : unit -> unit ref) ()
      val again = ((_prim "fiber_wait_park" : unit ref * (exn * exn) -> unit) (w, (Option, Option)); true)
                  handle Option => false | _ => true
    in if again then waits () else () end

  (* The last of an end in order: this fiber waits until what the files have
     been given by now has gone, and the others go on meanwhile, one of which
     may be who reads it. The user's interrupt ends that wait, which nothing
     else may, and the VM then does what it can without one. A program of one
     fiber has the VM wait. *)
  val files_end = _prim "files_end" : bool -> unit
  fun written () = if !RuneLock.fibers then files_end true handle _ => (ignore (mask true); files_end false) else ()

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
     asks for it too runs the rest of them: "Calls to exit do not return, but
     should cause the remainder of the functions registered with atExit to be
     executed." *)
  fun run () =
    let
      val was = mask true
      fun go () =
        case first actions of
          NONE => ()
        | SOME f => (called f; go ())
    in
      case RuneLock.change (ending, fn NotYet => (Begun, NotYet) | e => (e, e)) of
        NotYet => (masked := was; files_end false; go (); flushAll (); written ())
      | Begun => waits ()
      | By f => if f = self () then (go (); flushAll (); written ()) else waits ()
    end

  (* The end of a program by its last declaration: the epilogue, which every
     compiler links behind all else. A program may go on behind it all the
     same, where it has loaded the units of another (Runtime.load), whose last
     is that one's epilogue. It has an end of its own, for the actions that it
     registers from then on, and the mask that was there before this one,
     which is read while the end is still this fiber's: another worker's may
     ask for it from NotYet on. Where nothing comes behind, no call is made
     from here to the end of the run, so no interrupt is raised and this
     worker gives no other fiber a turn. *)
  fun ended () =
    (run (); let val was = !masked in ending := NotYet; ignore (mask was) end handle _ => ())
end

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

structure RuneExit =
struct
  val actions : (unit -> unit) list ref = ref []
  val running = ref false

  (* "Calls in f to atExit are ignored": once the actions run, none is added. *)
  fun atExit f = if !running then () else RuneLock.change (actions, fn fs => (f :: fs, ()))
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
    | SOME (_, f) => ((f () handle _ => ()); flushAll ())
  (* An uncaught exception ends the program without the epilogue, its actions
     not run; its streams are flushed all the same, by what the VM is given
     when the first has something to flush. *)
  val atUncaught = _prim "rt_uncaught" : (unit -> unit) -> unit
  val told = ref false
  fun hold flush =
    let val id = RuneLock.change (next, fn n => (n + 1, n))
    in
      if !told then () else (told := true; atUncaught (fn () => flushAll ()));
      RuneLock.change (holding, fn hs => ((id, flush) :: hs, id))
    end
  fun release id =
    let fun drop [] = [] | drop ((k, f) :: rest) = if k = id then rest else (k, f) :: drop rest
    in RuneLock.change (holding, fn hs => (drop hs, ())) end

  (* "The actions are executed in the reverse order of registration", and an
     action that raises an exception, or registers another, is ignored. *)
  fun run () =
    if !running then ()
    else
      (running := true;
       let
         fun go () =
           case first actions of
             NONE => ()
           | SOME f => ((f () handle _ => ()); go ())
       in go (); flushAll () end)
end

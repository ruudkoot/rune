(* Whether the machine was still while something was timed (docs/performance.md,
   The rule of a quiet run). A count of instructions does not ask; a run in
   cycles or seconds does, and one of several threads counts only when it was.

   What is looked at is the number of runnable threads beside this process, the
   fourth field of /proc/loadavg, twenty times over ten seconds: the load
   average is what ran in the last minute, and says it too late. *)
structure MeasureQuiet =
struct
  open MeasureCommon

  datatype state = Quiet | Loaded
  type look = {state : state, runnable : real, load : string}

  (* the most runnable threads, on average, of a machine that is still *)
  val most = 2.0

  fun load () = String.concatWith " " (List.take (String.tokens Char.isSpace (read "/proc/loadavg") @ ["-", "-", "-"], 3))
  fun running () =
    case String.tokens Char.isSpace (read "/proc/loadavg") of
      _ :: _ :: _ :: threads :: _ =>
        (case String.fields (fn c => c = #"/") threads of n :: _ => Real.fromInt (integer n - 1) | [] => 0.0)
    | _ => raise Failed "no /proc/loadavg to see a quiet machine by"

  fun look () : look =
    let
      val samples = 20
      fun go (0, sum) = sum
        | go (n, sum) = (OS.Process.sleep (Time.fromMilliseconds 500); go (n - 1, sum + running ()))
      val runnable = go (samples, 0.0) / Real.fromInt samples
    in {state = if runnable <= most then Quiet else Loaded, runnable = runnable, load = load ()} end

  (* `waited seconds` looks until the machine is still, for at most `seconds`:
     the run goes ahead all the same, and is an indication only *)
  fun waited seconds : look =
    let
      val start = Runtime.clock ()
      fun go () =
        let val seen = look ()
        in
          if #state seen = Quiet orelse Time.>= (Time.- (Runtime.clock (), start), Time.fromSeconds (LargeInt.fromInt seconds))
          then seen else go ()
        end
    in go () end

  fun name Quiet = "QUIET" | name Loaded = "LOADED"
  (* a run counts when the machine was still before it and after it *)
  fun both (first : look, last : look) = if #state first = Quiet andalso #state last = Quiet then Quiet else Loaded
  fun text (first : look, last : look) =
    name (both (first, last)) ^ ", " ^ fixed 1 (#runnable first) ^ " threads runnable before and "
    ^ fixed 1 (#runnable last) ^ " after, load " ^ #load first ^ " and " ^ #load last
end

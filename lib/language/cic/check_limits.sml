(* The limits of a check, on the VM's.

   Implements: CHECK_LIMITS *)
structure CheckLimits : CHECK_LIMITS =
struct
  type limits = {heap : int option, time : Time.time option}

  (* The heap's limit until the VM is told of it, and when time is over by
     `Runtime.clock`. *)
  val heap : int option ref = ref NONE
  val deadline : (Time.time * string) option ref = ref NONE

  fun megabytes n = Int.toString (n div 1048576) ^ " MiB"

  (* The VM takes no limit that is not below its own. *)
  fun watch (n, why) =
    if Runtime.catchHeapLimit (n, Verdict.Stop (Verdict.OutOfResources, why)) orelse n < 4096 then ()
    else watch (n - n div 8, why)

  fun poll () =
    (case !deadline of
       SOME (t, why) => if Time.>= (Runtime.clock (), t) then Verdict.exhausted why else ()
     | NONE => ();
     case !heap of
       SOME n =>
         if #heapSize (Runtime.stats ()) > n div 2
         then (heap := NONE; watch (n, "the limit on memory, " ^ megabytes n ^ ", was reached"))
         else ()
     | NONE => ())

  fun start ({heap = h, time} : limits) =
    (case h of SOME n => if n < 1 then raise Domain else () | NONE => ();
     heap := h;
     deadline :=
       Option.map (fn t => (Time.+ (Runtime.clock (), t),
                            "the limit on time, " ^ Time.fmt 0 t ^ " s, was reached")) time;
     ignore (Runtime.catchStackLimit
               (Verdict.Stop (Verdict.OutOfResources, "the limit on the stack was reached")));
     poll ())

  fun reason e =
    case e of
      Verdict.Stop (Verdict.Accepted, _) => NONE
    | Verdict.Stop s => SOME s
    | Size => SOME (Verdict.OutOfResources, "something was too large to make")
    | TermStore.Full => SOME (Verdict.OutOfResources, "the store of terms is full")
    | _ => NONE
end

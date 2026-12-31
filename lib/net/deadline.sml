(* The clock deadlines are read on: the current driver's, which
   `NetDriver.using` puts here for the fiber that calls it (the library's
   alone). *)
structure NetClock =
struct
  val now : (unit -> Time.time) Fiber.key = Fiber.key ()
end

(* Implements: NET_DEADLINE *)
structure NetDeadline :> NET_DEADLINE =
struct
  type t = Time.time option

  val never = NONE
  fun clock () = getOpt (Fiber.getLocal NetClock.now, Runtime.clock) ()
  fun now () = SOME (clock ())
  fun after d =
    if Time.< (d, Time.zeroTime) then now ()
    else (SOME (Time.+ (clock (), d)) handle Time.Time => NONE)
  fun at i = SOME i
  fun instant (d : t) = d
  fun earlier (NONE, b) = b
    | earlier (a, NONE) = a
    | earlier (SOME a, SOME b) = SOME (if Time.< (b, a) then b else a)
  fun remaining NONE = NONE
    | remaining (SOME i) =
        let val c = clock ()
        in
          if Time.< (c, i) then (SOME (Time.- (i, c)) handle Time.Time => NONE)
          else SOME Time.zeroTime
        end
  fun expired NONE = false
    | expired (SOME i) = not (Time.< (clock (), i))
  fun compare (NONE, NONE) = EQUAL
    | compare (NONE, SOME _) = GREATER
    | compare (SOME _, NONE) = LESS
    | compare (SOME a, SOME b) = Time.compare (a, b)
end

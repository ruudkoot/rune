(* The verdicts.

   Implements: VERDICT *)
structure Verdict : VERDICT =
struct
  datatype verdict = Accepted | Rejected | Declined | OutOfResources

  val all = [Accepted, Rejected, Declined, OutOfResources]

  fun toString v =
    case v of
      Accepted => "accepted"
    | Rejected => "rejected"
    | Declined => "declined"
    | OutOfResources => "out of resources"

  fun exitCode v =
    case v of
      Accepted => 0
    | Rejected => 1
    | Declined => 2
    | OutOfResources => 3

  val noAnswer = 4

  exception Stop of verdict * string

  fun reject why = raise Stop (Rejected, why)
  fun decline what = raise Stop (Declined, what)
  fun exhausted what = raise Stop (OutOfResources, what)
end

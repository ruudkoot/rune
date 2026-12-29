(* Checks inside a test: the failures of the test that runs, in reverse,
   and the number of its checks. *)
structure Expect :> EXPECT =
struct
  exception Failure of string

  val failures : string list ref = ref []
  val count = ref 0

  fun pass () = count := !count + 1
  fun failCheck message = (count := !count + 1; failures := message :: !failures)

  (* an exception as a message: `Fail` and `Failure` carry their own message,
     which not every compiler's exnMessage gives; otherwise name and message once *)
  fun describe (Fail m) = "Fail: " ^ m
    | describe (Failure m) = "Failure: " ^ m
    | describe e =
        let val n = exnName e and m = exnMessage e
        in if m = n orelse String.isPrefix (n ^ ":") m then m else n ^ ": " ^ m end

  fun check (label, f) =
    case (SOME (f ()) handle e => (failCheck (label ^ ": raised " ^ describe e); NONE)) of
      NONE => ()
    | SOME true => pass ()
    | SOME false => failCheck label

  fun that (label, b) = if b then pass () else failCheck label

  fun equal (same, show) (label, expected, f) =
    case (SOME (f ()) handle e => (failCheck (label ^ ": expected " ^ show expected ^ ", raised " ^ describe e); NONE)) of
      NONE => ()
    | SOME actual =>
        if same (expected, actual) then pass ()
        else failCheck (label ^ ": expected " ^ show expected ^ ", got " ^ show actual)

  fun eq show (label, expected, f) = equal (op =, show) (label, expected, f)

  fun raises (label, isIt, f) =
    case ((ignore (f ()); NONE) handle e => SOME e) of
      NONE => failCheck (label ^ ": no exception raised")
    | SOME e =>
        case (SOME (isIt e) handle e' => (failCheck (label ^ ": exception predicate raised " ^ describe e'); NONE)) of
          NONE => ()
        | SOME true => pass ()
        | SOME false => failCheck (label ^ ": unexpected exception " ^ describe e)

  fun fail message = raise Failure message

  datatype outcome = Pass | Fail of string list | Error of string

  fun run f =
    let
      val prevFailures = !failures
      val prevCount = !count
      val () = (failures := []; count := 0)
      val outcome =
        (f (); case !failures of [] => Pass | fs => Fail (rev fs))
        handle Failure m => Fail (rev (m :: !failures))
             | e => Error (describe e)
      val checks = !count
      val () = (failures := prevFailures; count := prevCount)
    in
      {outcome = outcome, checks = checks}
    end
end

(* IntInf's magnitude budget (--intinf-max-bits 128, its .vmargs) refused
   with Size by the operation that would make a number past it, before it
   makes anything, on whichever arithmetic the VM selects (GMP's or its
   own): each refusal is caught, the numbers made before it are unchanged,
   and a request one bit smaller succeeds. *)
structure I = IntInf
val two = I.fromInt 2
val big = I.pow (two, 100)
val made = I.toString big

fun attempt (name, request : unit -> I.int, smaller : unit -> I.int) =
  let
    val got = I.toString (request ()) handle Size => "Size"
    val small = I.toString (smaller ())
  in
    print (name ^ ": " ^ got ^ ", then " ^ small ^ "\n");
    if I.toString big = made then () else print (name ^ ": a number made before it changed\n")
  end

val () = List.app attempt
  [("+", fn () => I.+ (I.pow (two, 127), I.pow (two, 127)), fn () => I.+ (I.pow (two, 127), I.pow (two, 126))),
   ("-", fn () => I.- (I.~ (I.pow (two, 127)), I.pow (two, 127)), fn () => I.- (I.~ (I.pow (two, 126)), I.pow (two, 126))),
   ("*", fn () => I.* (big, big), fn () => I.* (big, two)),
   ("pow", fn () => I.pow (two, 128), fn () => I.pow (two, 127)),
   ("<<", fn () => I.<< (big, 0w28), fn () => I.<< (big, 0w27)),
   ("fromString", fn () => valOf (I.fromString "340282366920938463463374607431768211456"),
    fn () => valOf (I.fromString "340282366920938463463374607431768211455")),
   (* a stream of digits without an end *)
   ("scan", fn () => #1 (valOf (I.scan StringCvt.DEC (fn () => SOME (#"7", ())) ())),
    fn () => #1 (valOf (I.scan StringCvt.DEC (fn n => if n = 0 then NONE else SOME (#"7", n - 1)) 38)))]

(* and the program carries on *)
val () = print (I.toString (I.div (I.pow (two, 127), big)) ^ "\n")

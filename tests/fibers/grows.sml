(* A program that grows while its fibers run on other workers: the units whose
   files are named are loaded one after another and each run (Runtime.load,
   tests/units/load.sml), which moves the program's code, its constants and
   its globals. Two fibers read all three meanwhile, over and over: functions
   of the program's own, called through a cell, strings that are its
   constants, and cells that are its globals. *)
val stop = Atomic.new false and over = Atomic.new 0 and wrong = Atomic.new 0 and rounds = Atomic.new 0
val table = Array.tabulate (50, fn i => i * i)
val say : (int -> string) ref = ref (fn 0 => "nought" | 1 => "one" | 2 => "two" | 3 => "three" | 4 => "four" | _ => "many")
fun word 0 = "nought" | word 1 = "one" | word 2 = "two" | word 3 = "three" | word 4 = "four" | word _ = "many"
fun once n =
  if n = 0 then true
  else !say (n mod 7) = word (n mod 7) andalso Array.sub (table, n mod 50) = (n mod 50) * (n mod 50) andalso size (Int.toString n ^ "constant") > 8 andalso once (n - 1)
fun busy () =
  if Atomic.get stop then ignore (Atomic.fetchAdd (over, 1))
  else (if once 200 handle _ => false then () else ignore (Atomic.fetchAdd (wrong, 1)); ignore (Atomic.fetchAdd (rounds, 1)); busy ())
val _ = Fiber.spawn busy
val _ = Fiber.spawn busy
fun until (c, n) = if Atomic.get c < n then (Fiber.yield (); until (c, n)) else ()
fun load [] = ()
  | load (file :: rest) = (until (rounds, Atomic.get rounds + 1); Runtime.load file (); load rest)
val () = load (CommandLine.arguments ()) handle Fail s => print ("refused: " ^ s ^ "\n")
val () = until (rounds, Atomic.get rounds + 10)
val () = Atomic.set (stop, true)
val () = until (over, 2)
val () = print ("the others: " ^ Int.toString (Atomic.get wrong) ^ " wrong\n")

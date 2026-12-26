(* MODE N: N operations of one kind on cells that fibers share (Atomic), each
   in a loop of its own, whose price is part of the operation's: but for the
   mask, one addition to a counter, as basics.sml's assign is on a plain ref.
   The count goes to standard output, and which mode ran, to standard error. *)
val (mode, n) =
  case CommandLine.arguments () of
    [mode, n] => (mode, valOf (Int.fromString n))
  | _ => raise Fail "atomics expects MODE N"
fun out v = print (Int.toString v ^ "\n")
val () =
  case mode of
    "swap" =>
      let
        val c = Atomic.new 0
        fun add () =
          let val k = Atomic.ticket c
          in if Atomic.compareAndSet (c, k, Atomic.value k + 1) then () else add () end
        fun go i = if i = n then () else (add (); go (i + 1))
      in go 0; out (Atomic.get c) end
  | "add" =>
      let val c = Atomic.new 0 fun go i = if i = n then () else (ignore (Atomic.fetchAdd (c, 1)); go (i + 1))
      in go 0; out (Atomic.get c) end
  | "exchange" =>
      let val c = Atomic.new 0 fun go i = if i = n then () else (ignore (Atomic.exchange (c, i)); go (i + 1))
      in go 0; out (Atomic.get c) end
  | "lock" =>
      let
        val free = Atomic.new false
        val r = ref 0
        fun acquire () = if Atomic.exchange (free, true) then acquire () else ()
        fun go i = if i = n then () else (acquire (); r := !r + 1; Atomic.set (free, false); go (i + 1))
      in go 0; out (!r) end
  | "elements" =>
      let
        val a = Atomic.Array.array (8, 0)
        fun add i =
          let val k = Atomic.Array.ticket (a, i)
          in if Atomic.Array.compareAndSet (a, i, k, Atomic.value k + 1) then () else add i end
        fun go i = if i = n then () else (add (i mod 8); go (i + 1))
      in go 0; out (Atomic.Array.get (a, 7)) end
  | "mask" =>
      let
        fun go (i, masked) =
          if i = n then masked
          else go (i + 1, if Runtime.maskInterrupt (Runtime.maskInterrupt true) then masked + 1 else masked)
      in out (go (0, 0)) end
  | _ => raise Fail ("atomics has no mode " ^ mode)
val () = TextIO.output (TextIO.stdErr, mode ^ " " ^ Int.toString n ^ " done\n")

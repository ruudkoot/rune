(* read by tests/repl/positions.in, a part at a time: `raises`, which is
   copied into what calls it, is on lines 5 and 6, and `calls` on line 10 *)


fun raises () =
  1 + (raise Fail "x");



fun calls () = raises () + 1;

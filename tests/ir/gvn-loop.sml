(* dump: --passes=trees,shake,gvn --dump-after=gvn *)
(* A constant in a loop, which gvn shares in its block alone (Gvn, near;
   ir-and-optimization M22). In loop, the 1000 of the head's test is not
   that of the arms, each of which makes its own beside its use, where
   tier 2 folds it in the instruction; shared, it held a register through
   every turn (tests/perf's dispatch_word). In the arm for 1 the second
   1000 is the first's, in one block. What is made of two equal constants
   is still shared: i mod 1000, of the head's 1000, is the arms' too. In
   once, which has no loop, the arms' 1000 is the test's. *)
fun loop (i : int, s : int) =
  if i mod 1000 = 999 then s
  else
    case s of
      0 => loop (i + 1, i mod 1000)
    | 1 => loop (i + 1000, s + 1000)
    | _ => loop (i + 1, s - 1000)
fun once (i : int, s : int) =
  if i > 1000 then s + 1000 else s - 1000
val r = loop (once (3, 4), 5)

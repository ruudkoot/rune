(* Item: Appendix G.8 [minor]. "The formal rules of the Definition actually
   imply the exact opposite, namely that an implementation may never reject
   a program that results in undetermined types at the toplevel": for val r
   = ref nil; r := [true]; "bool is a perfectly valid choice" for rule 2.
   Book: prints:true -- the derivation with tau = bool elaborates every
   program; an interactive top level can only report the type undetermined
   after the first.
   Fix:  prints:true -- option (1), the formal rules; option (2), the
   comment made a further restriction, is reject(toplevel-free-tyvar) at the
   first program (HaMLet).
   Tests: the item's program, with the determined value printed. *)
val r = ref nil;
val () = r := [true];
val () = print (case !r of true :: _ => "true\n" | _ => "false\n");

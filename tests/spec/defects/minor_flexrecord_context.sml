(* Item: Section 4.11, item 1 [minor]. "The program context" must determine
   the type of a flexible record, but the Definition "does not specify any
   bounds on the size of this context. Unlimited context is clearly
   infeasible ... The context should thus be restricted to at least the
   innermost value declaration surrounding the flexible record pattern."
   Book: prints:1 -- the whole program is context enough.
   Fix:  reject(flex-record) -- the row of #x r is still open at the end of
   fun getX (HaMLet).
   Tests: a selector in a function generalised before any use fixes its
   record type. *)
fun getX r = #x r
val a = getX {x = 1, y = 2}
val () = print (Int.toString a ^ "\n")

(* Item: Section 5.7, rules 87 and 89 [minor]. "The side conditions on free
   type variables in rules 87 and 89 do not have the effect that obviously
   was intended" (Section G.8): they rule out free semantic type variables,
   not undetermined types.
   Book: prints:ok -- rule 2 chooses some monotype for nil; tyvars(E) is
   empty whatever it chooses, so rule 87 accepts val r = ref nil.
   Fix:  prints:ok -- Rossberg's option (1): take the formal rules as they
   are; G.8's intent, and HaMLet since 1.1.1, is reject(toplevel-free-tyvar).
   Tests: a top-level declaration that leaves a type undetermined and never
   determines it. *)
val r = ref nil
val () = print "ok\n"

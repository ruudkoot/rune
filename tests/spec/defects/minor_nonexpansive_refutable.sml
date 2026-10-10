(* Item: Section 4.8 [minor]. "The definition of non-expansiveness is purely
   syntactic and does only consider the right-hand side of a binding.
   However, an exception may result from matching against a non-exhaustive
   pattern on the left-hand side."
   Book: prints:ok -- the right-hand side is non-expansive, f is generalised
   (rule 15) and used at int and bool; Section 4.11 item 3 asks a report on
   the refutable pattern.
   Fix:  reject(type-mismatch) -- a binding with a refutable pattern treated
   as expansive would leave f monomorphic (no fix is proposed; HaMLet keeps
   the Definition as is).
   Tests: a polymorphic binding through a refutable pattern. *)
val f :: _ = [fn x => x]
val a = f 1
val b = f true
val () = print (if b andalso a = 1 then "ok\n" else "no\n")

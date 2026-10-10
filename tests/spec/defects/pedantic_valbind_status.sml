(* Item: Section 2.9 [pedantic]. The restriction that a valbind may not bind
   the same identifier twice is not syntactic: it depends on the identifier
   status of the vids in the patterns, which elaboration derives.
   Book: prints:ok -- C is a constructor in both patterns, so the valbind
   binds no identifier at all and the restriction is met.
   Fix:  prints:ok -- a side condition of the static rules gives the same
   verdict; only a purely syntactic check would reject (duplicate-variable).
   Tests: whether the duplicate-binding check consults identifier status. *)
datatype t = C
val C = C and C = C
val () = print "ok\n"

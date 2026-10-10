(* Item: Section 5.7, rule 72 [pedantic]. "Just like in the core language,
   rule 72 concerning datatype replication does not actually require the
   type to be a datatype."
   Book: prints:ok -- rule 72 copies the type structure of s, (int, {}), to
   t, and the structure matches.
   Fix:  reject(datatype-expected) -- a replication of a type that is not a
   datatype; no oracle here implements it.
   Tests: datatype replication of a definitional type specification. *)
signature S = sig
  type s = int
  datatype t = datatype s
end
structure X : S = struct type s = int type t = int end
val () = print "ok\n"

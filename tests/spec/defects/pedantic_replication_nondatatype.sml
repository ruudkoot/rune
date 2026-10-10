(* Item: Section 4.10, rule 18 [pedantic]. "Rule 18 concerning datatype
   replication does not actually require the type to be a datatype"
   (datatype t = datatype unit is legal); the same for rule 72.
   Book: prints:1 -- rule 18 copies the type structure of s, whose value
   environment is empty, and t is int.
   Fix:  reject(datatype-expected) -- a replication of a type that is not a
   datatype; no oracle here implements it (HaMLet: "we have no reason to
   change it").
   Tests: replication of a type abbreviation, with a value at the replica. *)
type s = int
datatype t = datatype s
val x : t = 1
val () = print (Int.toString x ^ "\n")

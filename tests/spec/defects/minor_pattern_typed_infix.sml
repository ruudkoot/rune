(* Item: Appendix B, Figure 22 [minor]. "There is no such disambiguation for
   patterns. This implies that a pattern like x:t ++ y could be parsed if ++
   was an appropriate infix constructor."
   Book: prints:3 -- pat ::= pat : ty | pat1 vid pat2 parses (x : int) ++ y.
   Fix:  reject(unbound-identifier) -- the grammar "obviously implemented by
   all SML systems": an infpat has no type annotation, so int ++ y is read
   as a type and ++ is not a type constructor (HaMLet: "constructor
   application always has higher precedence than type annotation").
   Tests: a typed pattern as the left operand of an infix constructor. *)
infix 5 ++
datatype t = ++ of int * int
fun f (x : int ++ y) = x + y
val () = print (Int.toString (f (1 ++ 2)) ^ "\n")

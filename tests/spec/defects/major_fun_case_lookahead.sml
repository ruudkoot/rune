(* Item: Appendix B [major]. "The infinite look-ahead required to parse
   combinations of function clauses and case expressions, like in fun f x =
   case e1 of z => e2 | f y = e3. According to the grammar this ought to be
   legal. However ... there is no SML implementation being able to parse the
   above fragment."
   Book: prints:2 -- the only parse in the grammar has two clauses, since
   | f y = 2 is not a match rule.
   Fix:  reject(syntax) -- the proposed restriction: "the expressions exp_1
   to exp_m-1 in a fvalbind may not terminate with a match" (HaMLet is "no
   better in this regard").
   Tests: the item's fragment, applied so that the second clause answers. *)
fun f 0 = case 0 of z => 1
  | f y = 2
val () = print (Int.toString (f 5) ^ "\n")

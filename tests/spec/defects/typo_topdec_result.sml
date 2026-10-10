(* Item: Section 7.3, rules 184 to 186 [typo]. "The rules for toplevel
   declarations are wrong: in the conclusions, the result right of the
   arrow must be B'<+B''> instead of B'<'>".
   Book: ill-defined -- read as B' alone, a topdec sigdec topdec yields the
   signature's basis only and loses X, so the next program's X.y is
   unbound (reject(unbound-identifier)).
   Fix:  prints:2 -- B' + B''.
   Tests: a signature declaration followed by a structure declaration in
   one topdec (no semicolon between), then a use of the structure. *)
signature S = sig end
structure X = struct val y = 2 end;
val () = print (Int.toString X.y ^ "\n");

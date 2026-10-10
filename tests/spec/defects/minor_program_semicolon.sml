(* Item: Section 8 [minor]. The note "no topdec may contain, as an initial
   segment, a strdec followed by a semicolon" is not sufficient: dec1; dec2;
   "can be first reduced to dec;, then to strdec;, and finally program",
   which "results in quite different behaviour with respect to program
   execution".
   Book: ambiguous(reject(overload)+prints:one/reject(overload)) --
   as three programs the first prints one, the second fails and the third
   prints two (prints:one, then two); as one program nothing is printed.
   Fix:  reject(overload)+prints:one -- the note's intention: every
   top-level semicolon ends a program (HaMLet reduces to strdec first).
   Tests: three semicolon-terminated declarations, the middle one failing. *)
val () = print "one\n";
val bad = true + 1;
val () = print "two\n";

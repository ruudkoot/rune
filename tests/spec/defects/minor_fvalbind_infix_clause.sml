(* Item: Appendix B, Figure 21 [minor]. "The syntax given for fvalbind is
   incomplete, as is pointed out by the corresponding note. This is not
   really a bug but sloppy enough to cause some divergence among
   implementations."
   Book: prints:6 -- the note admits (atpat1 vid atpat2) atpat3 ... as a
   clause though the figure does not.
   Fix:  prints:6 -- HaMLet's fpat grammar writes the form out.
   Tests: an infixed clause with a further curried argument. *)
infix 6 +++
fun (x +++ y) z = x + y + z
val () = print (Int.toString ((1 +++ 2) 3) ^ "\n")

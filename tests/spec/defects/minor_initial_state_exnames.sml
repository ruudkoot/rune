(* Item: Appendix D [minor]. "The Definition does specify the minimal
   initial basis but it does not specify what the initial state has to
   contain. Of course, it should at least contain the exception names Match
   and Bind."
   Book: nondeterministic(prints:ok/prints:E-caught-Match) -- with Match
   not in the exception names of s0, rule 138 may generate E's name equal to
   Match's and the first handler would catch it.
   Fix:  prints:ok -- s0 = ({}, {Match, Bind}) (HaMLet).
   Tests: a fresh exception beside a raised Match. *)
exception E
val () = (raise Match) handle E => print "E caught Match\n"
                             | Match => print "ok\n"

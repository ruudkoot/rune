(* rt.size: the magnitude of a long integer may be a string whose length takes
   the escape too (rt.size_escape): of 2^24 bits, 2^21 bytes and one more,
   here, each arithmetic that reads it given its whole length *)
val big = IntInf.<< (1, 0w16777216)
val more = IntInf.+ (big, 1)
val () = print (IntInf.toString (IntInf.- (more, big)) ^ " " ^ Int.toString (IntInf.log2 big) ^ " "
                ^ Bool.toString (IntInf.< (big, more)) ^ " " ^ Bool.toString (big = more) ^ " "
                ^ IntInf.toString (IntInf.andb (more, 255)) ^ " " ^ IntInf.toString (IntInf.~>> (big, 0w16777210)) ^ " "
                ^ IntInf.toString (IntInf.div (big, IntInf.<< (1, 0w16777200))) ^ "\n")

(* Date.fmt gives the characters of its format that are no conversion as they
   are, a NUL too, and all of them *)
val d = Date.fromTimeUniv Time.zeroTime
val () = print (String.toString (Date.fmt "%Y\000%m\000\000%d\000" d) ^ "\n")

(* an or-pattern in each of ten columns: a rule of 1024 rows, which are looked
   at a column at a time, in the 1000 steps the match has *)
datatype bit = Z | O
fun all ((Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O)) = "all"
  | all _ = "none"
fun last ((Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), Z) = "Z"
  | last (_, _, _, _, _, _, _, _, _, _, O) = "O"
fun some ((Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), (Z | O), Z) = "some"
val () = print (all (Z, O, Z, O, Z, O, Z, O, Z, O) ^ last (Z, O, Z, O, Z, O, Z, O, Z, O, O) ^ some (O, O, O, O, O, O, O, O, O, O, Z) ^ "\n")

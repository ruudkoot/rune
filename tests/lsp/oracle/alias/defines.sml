(* what is above a structure moves it *)
structure A = struct structure P = struct val x = 1 end structure Q = struct val x = 2 end end

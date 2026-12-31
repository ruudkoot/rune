(* a flexible record that is to be a field of itself, through another *)
fun f (x, y) = (#a x y; #b y; [x, y])

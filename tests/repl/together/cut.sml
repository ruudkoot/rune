(* Used by a fiber of uses.in that is interrupted before it comes to its
   first wait, whatever it is at then *)
val beforeCut = "there";
val cut = (Fiber.yield (); 1);
val afterCut = 2;

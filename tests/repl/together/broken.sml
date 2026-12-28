(* Used by a fiber of uses.in: its third declaration does not compile, and
   the two before it stay *)
datatype broken = Broken of int;
val beforeBroken = case Broken 4 of Broken n => n;
val broken : string = beforeBroken;
val afterBroken = 5;

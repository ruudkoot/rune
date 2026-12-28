(* Used by a fiber of uses.in: its third declaration raises *)
exception Third of string;
val beforeRaise = "kept";
val raised = if size beforeRaise = 4 then raise Third beforeRaise else 0;
val afterRaise = 5;

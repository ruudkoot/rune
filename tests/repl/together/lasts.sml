(* Used by a fiber of reload.in, which goes on when the session has gone back
   to its start, and once more by :reload! itself, when it waits no more.
   Compiler.lineLength is what says so, since the session has no other names
   then that were there before *)
val lastsBefore = 1;
val lasts = if !Compiler.lineLength = 80 then (Compiler.lineLength := 81; while !Compiler.lineLength = 81 do Fiber.yield (); 2) else 3;
val lastsAfter = 4;

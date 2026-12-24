fun loop (n : int) = if n = 0 then 0 else (if n mod 10000000 = 5000000 then (print "looping\n"; TextIO.flushOut TextIO.stdOut) else (); loop (n - 1))
val _ = loop 100000000000

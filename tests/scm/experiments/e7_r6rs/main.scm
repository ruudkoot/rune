#!r6rs
(import (rnrs base (6))
        (rnrs io simple (6))
        (e7 driver (1)))

(display "e7_r6rs=")
(display (e7-r6rs-run 10))
(newline)

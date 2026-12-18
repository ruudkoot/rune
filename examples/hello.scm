;; The classic, in R7RS-small Scheme. Run it on rscheme's interpreter, or compile and run:
;;   bin/rscheme examples/hello.scm
;;   bin/rscheme examples/hello.scm -o hello.rbc && bin/runevm hello.rbc
(import (scheme base) (scheme write))
(display "Hello, world!")
(newline)

#!r6rs
(import (rnrs))
(let ((v (rationalize 3/10 1/10))
      (bv #vu8(1 2 255)))
  (write (vector v (bytevector-u8-ref bv 2) (fixnum? 123) (eq? #f '())))
  (newline))
(let ((a (list 1 2 3)))
  (display (fold-left + 0 a))
  (newline))

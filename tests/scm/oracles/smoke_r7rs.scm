(import (scheme base) (scheme char) (scheme write))
(define-record-type <pt>
  (make-pt x y)
  pt?
  (x pt-x)
  (y pt-y))
(let-values (((q r) (floor/ -7 3)))
  (write (vector q r (pt-x (make-pt 4 5)) (bytevector-length #u8(10 20 30))
                 (string-foldcase "STRASSE") (eq? #f '())))
  (newline))

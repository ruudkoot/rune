(import (scheme base) (scheme write) (e7 stats) (e7 macros))

(let ((res (+ (compute-summary 20) (with-scaled 4 5 10))))
  (display "e7_r7rs=")
  (display res)
  (newline))

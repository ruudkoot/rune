;;;; E7A Main entry point

(in-package :e7-app)

(let* ((a (compute-total 20))
       (b (sum-polys 2 3 5 4 7))
       (c (sum-divmod 25 6))
       (d (with-scaled (4 5) (factorial-acc 5)))
       (ans (+ a b c d)))
  (format t "e7_proj=~D~%" ans))

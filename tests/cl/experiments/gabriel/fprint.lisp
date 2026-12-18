;;;; Gabriel benchmark: fprint (structured S-expression file output)

(defun fprint-init (m n atoms)
  (let ((atoms (copy-list atoms)))
    (labels ((build (m n)
               (if (= m 0)
                   (copy-list atoms)
                   (let ((res nil))
                     (dotimes (i n (nreverse res))
                       (push (build (1- m) n) res))))))
      (build m n))))

(defun fprint-once (path obj)
  (with-open-file (out path
                       :direction :output
                       :if-exists :supersede
                       :if-does-not-exist :create)
    (dotimes (i 2)
      (prin1 obj out)
      (terpri out)))
  (with-open-file (in path :direction :input)
    (file-length in)))

(defun run-fprint (n)
  (let ((path "e6_fprint_tmp.dat")
        (obj (fprint-init 2 3 '(a b c d)))
        (acc 0))
    (unwind-protect
        (dotimes (i n acc)
          (incf acc (if (> (fprint-once path obj) 0) 1 0)))
      (when (probe-file path)
        (delete-file path)))))

(format t "fprint=~D~%" (run-fprint 1))

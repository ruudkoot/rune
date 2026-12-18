;;;; Gabriel benchmark: fread (structured S-expression file input)

(defun fread-init (m n atoms)
  (labels ((build (m n)
             (if (= m 0)
                 (copy-list atoms)
                 (let ((res nil))
                   (dotimes (i n (nreverse res))
                     (push (build (1- m) n) res))))))
    (build m n)))

(defun tree-count (x)
  (if (atom x) 1 (+ (tree-count (car x)) (tree-count (cdr x)))))

(defun run-fread (n)
  (let ((path "e6_fread_tmp.dat")
        (obj (fread-init 3 4 '(a b c d e f g h)))
        (acc 0))
    (with-open-file (out path
                         :direction :output
                         :if-exists :supersede
                         :if-does-not-exist :create)
      (prin1 obj out)
      (terpri out))
    (unwind-protect
        (dotimes (i n acc)
          (with-open-file (in path :direction :input)
            (let ((form (read in)))
              (incf acc (tree-count form)))))
      (when (probe-file path)
        (delete-file path)))))

(format t "fread=~D~%" (run-fread 2))

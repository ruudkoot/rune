;;;; Common Lisp microbenchmark: ANSI FORMAT directives into string streams

(defun format-once (i items)
  (with-output-to-string (s)
    (format s "[~4,'0D] ~R: ~{~A~^, ~} (~:[even~;odd~])"
            i (mod i 100) items (oddp i))))

(defun run-format-bench (n)
  (let ((items '(alpha beta gamma delta))
        (acc 0))
    (dotimes (i n acc)
      (incf acc (length (format-once i items))))))

(format t "format_bench=~D~%" (run-format-bench 30))

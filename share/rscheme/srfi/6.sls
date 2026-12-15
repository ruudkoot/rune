#!r6rs
(library (srfi 6)
  (export open-input-string open-output-string get-output-string)
  (import (rnrs base (6))
          (rnrs control (6))
          (rnrs io ports (6))
          (rnrs hashtables (6))
          (rnrs mutable-pairs (6)))

  (define %str-out-table (make-eq-hashtable))

  (define (open-input-string str)
    (unless (string? str)
      (assertion-violation 'open-input-string "expected string" str))
    (open-string-input-port str))

  (define (open-output-string)
    (let-values (((port extract!) (open-string-output-port)))
      (hashtable-set! %str-out-table port (cons "" extract!))
      port))

  (define (get-output-string port)
    (let ((entry (hashtable-ref %str-out-table port #f)))
      (unless entry
        (assertion-violation 'get-output-string "expected string output port" port))
      (let* ((chunk ((cdr entry)))
             (full (if (= (string-length chunk) 0)
                       (car entry)
                       (let ((s (string-append (car entry) chunk)))
                         (set-car! entry s)
                         s))))
        full))))

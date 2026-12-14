(define-library (srfi 27)
  (import (scheme base)
          (scheme file)
          (scheme time))
  (export
    random-integer random-real
    default-random-source
    make-random-source random-source?
    random-source-state-ref random-source-state-set!
    random-source-randomize! random-source-pseudo-randomize!
    random-source-make-integers random-source-make-reals)
  (begin
    (define %srfi-error error)
    (define %exact exact)
    (define %inexact inexact)
    (define (%read-entropy-bytes n)
      (guard (ex (#t #f))
        (let ((p (open-binary-input-file "/dev/urandom")))
          (let ((bv (read-bytevector n p)))
            (close-port p)
            bv))))
    (define-record-type <random-source>
      (%make-rs s10 s11 s12 s20 s21 s22)
      random-source?
      (s10 %rs-s10 %rs-set-s10!)
      (s11 %rs-s11 %rs-set-s11!)
      (s12 %rs-s12 %rs-set-s12!)
      (s20 %rs-s20 %rs-set-s20!)
      (s21 %rs-s21 %rs-set-s21!)
      (s22 %rs-s22 %rs-set-s22!)))
  (include "srfi-27.scm"))

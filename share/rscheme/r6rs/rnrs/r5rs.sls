#!r6rs
(library (rnrs r5rs (6))
  (export
    exact->inexact inexact->exact
    quotient remainder modulo
    delay force
    null-environment scheme-report-environment)

  (import
    (rnrs base (6))
    (rnrs control (6))
    (rnrs eval (6)))

  (define (exact->inexact z)
    (unless (number? z)
      (assertion-violation 'exact->inexact "expected number" z))
    (inexact z))

  (define (inexact->exact z)
    (unless (number? z)
      (assertion-violation 'inexact->exact "expected number" z))
    (exact z))

  (define (%check-int-pair who n1 n2)
    (unless (and (real? n1) (integer? n1))
      (assertion-violation who "expected integer" n1))
    (unless (and (real? n2) (integer? n2) (not (zero? n2)))
      (assertion-violation who "expected non-zero integer" n2)))

  (define (quotient n1 n2)
    (%check-int-pair 'quotient n1 n2)
    (let* ((inx (or (inexact? n1) (inexact? n2)))
           (a (exact n1))
           (b (exact n2))
           (q0 (div (abs a) (abs b)))
           (q (if (eq? (< a 0) (< b 0)) q0 (- q0))))
      (if inx (inexact q) q)))

  (define (remainder n1 n2)
    (%check-int-pair 'remainder n1 n2)
    (let* ((inx (or (inexact? n1) (inexact? n2)))
           (a (exact n1))
           (b (exact n2))
           (q0 (div (abs a) (abs b)))
           (q (if (eq? (< a 0) (< b 0)) q0 (- q0)))
           (r (- a (* q b))))
      (if inx (inexact r) r)))

  (define (modulo n1 n2)
    (%check-int-pair 'modulo n1 n2)
    (let* ((inx (or (inexact? n1) (inexact? n2)))
           (a (exact n1))
           (b (exact n2))
           (q0 (div (abs a) (abs b)))
           (q (if (eq? (< a 0) (< b 0)) q0 (- q0)))
           (r (- a (* q b)))
           (m (if (and (not (zero? r)) (not (eq? (< r 0) (< b 0))))
                  (+ r b)
                  r)))
      (if inx (inexact m) m)))

  (define %r5rs-eval-env
    (environment '(rnrs base (6)) '(rnrs r5rs (6))))

  (define %make-r5rs-promise
    (eval '(lambda (thunk) (delay (thunk))) %r5rs-eval-env))

  (define force
    (eval 'force %r5rs-eval-env))

  (define null-environment
    (eval 'null-environment %r5rs-eval-env))

  (define scheme-report-environment
    (eval 'scheme-report-environment %r5rs-eval-env))

  (define-syntax delay
    (syntax-rules ()
      ((delay expr)
       (%make-r5rs-promise (lambda () expr)))))
)

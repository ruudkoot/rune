;;; R7RS (scheme lazy) implementation:
;;; Space-safe iterative delay-force, re-entrant force, and multiple values.

(define-record-type <promise>
  (%make-promise-rec box)
  promise?
  (box %promise-box %set-promise-box!))

(define (%make-done1 x)
  (%make-promise-rec (cons 'done1 x)))

(define %pack-done
  (case-lambda
    ((x) (%make-done1 x))
    (vals (%make-promise-rec (cons 'doneN vals)))))

(define (make-promise obj)
  (if (promise? obj)
      obj
      (%make-done1 obj)))

(define-syntax delay-force
  (syntax-rules ()
    ((delay-force expr)
     (%make-promise-rec (cons 'lazy (lambda () expr))))))

(define-syntax delay
  (syntax-rules ()
    ((delay expr)
     (%make-promise-rec
       (cons 'lazy
             (lambda ()
               (call-with-values (lambda () expr) %pack-done)))))))

(define (force obj)
  (if (not (promise? obj))
      obj
      (let ((box (%promise-box obj)))
        (cond
          ((eq? (car box) 'done1) (cdr box))
          ((eq? (car box) 'doneN) (apply values (cdr box)))
          (else
           (let ((p ((cdr box))))
             (let ((cur-box (%promise-box obj)))
               (if (not (eq? (car cur-box) 'lazy))
                   (force obj)
                   (if (not (promise? p))
                       (error "delay-force: expression did not evaluate to a promise" p)
                       (let ((p-box (%promise-box p)))
                         (set-car! cur-box (car p-box))
                         (set-cdr! cur-box (cdr p-box))
                         (%set-promise-box! p cur-box)
                         (force obj)))))))))))

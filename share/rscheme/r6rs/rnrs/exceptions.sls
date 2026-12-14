#!r6rs
(library (rnrs exceptions (6))
  (export
    with-exception-handler
    guard
    raise
    raise-continuable
    else
    =>)
  (import
    (rename (rscheme core)
            (with-exception-handler core:with-exception-handler)
            (raise core:raise)
            (raise-continuable core:raise-continuable))
    (for (except (rscheme core) assert with-exception-handler raise raise-continuable) expand)
    (rnrs conditions))

  (define %continuable-box (vector #t))

  (define (with-exception-handler handler thunk)
    (if (not (procedure? handler))
        (raise (condition (make-assertion-violation)
                          (make-who-condition 'with-exception-handler)
                          (make-message-condition "handler must be a procedure")
                          (make-irritants-condition (list handler))))
        #f)
    (if (not (procedure? thunk))
        (raise (condition (make-assertion-violation)
                          (make-who-condition 'with-exception-handler)
                          (make-message-condition "thunk must be a procedure")
                          (make-irritants-condition (list thunk))))
        #f)
    (core:with-exception-handler
      (lambda (ex)
        (let ((was-cont (vector-ref %continuable-box 0)))
          (vector-set! %continuable-box 0 #t)
          (let ((res (handler ex)))
            (if was-cont
                res
                (raise (condition (make-non-continuable-violation)
                                  (make-who-condition 'raise)
                                  (make-message-condition "exception handler returned normally")))))))
      thunk))

  (define (raise obj)
    (vector-set! %continuable-box 0 #f)
    (core:raise-continuable obj)
    (vector-set! %continuable-box 0 #t)
    (core:raise (condition (make-non-continuable-violation)
                           (make-who-condition 'raise)
                           (make-message-condition "exception handler returned normally"))))

  (define (raise-continuable obj)
    (vector-set! %continuable-box 0 #t)
    (core:raise-continuable obj))

  (define-syntax guard
    (lambda (stx)
      (letrec
        ((stx->list
           (lambda (s)
             (syntax-case s ()
               (() '())
               ((a . d) (cons #'a (stx->list #'d)))
               (_ #f))))
         (expand-clauses
           (lambda (reraise-id cs)
             (if (null? cs)
                 (with-syntax ((r reraise-id)) #'(r))
                 (let ((cl (car cs))
                       (rest (cdr cs)))
                   (syntax-case cl (else =>)
                     ((kw e1 e2 ...)
                      (and (identifier? #'kw) (free-identifier=? #'kw #'else))
                      (if (null? rest)
                          #'(begin e1 e2 ...)
                          (syntax-violation 'guard "else clause must be last in guard" stx cl)))
                     ((test kw proc)
                      (and (identifier? #'kw) (free-identifier=? #'kw #'=>))
                      (with-syntax ((next (expand-clauses reraise-id rest)))
                        #'(let ((tmp test))
                            (if tmp (proc tmp) next))))
                     ((test)
                      (with-syntax ((next (expand-clauses reraise-id rest)))
                        #'(let ((tmp test))
                            (if tmp tmp next))))
                     ((test e1 e2 ...)
                      (with-syntax ((next (expand-clauses reraise-id rest)))
                        #'(if test (begin e1 e2 ...) next)))
                     (_
                      (syntax-violation 'guard "malformed guard clause" stx cl))))))))
        (syntax-case stx ()
          ((_ (var clause ...) e1 e2 ...)
           (identifier? #'var)
           (let ((cs (stx->list #'(clause ...)))
                 (reraise-id (car (generate-temporaries '(reraise)))))
             (with-syntax ((rr reraise-id)
                           (dispatch (expand-clauses reraise-id cs)))
               #'((call/cc
                    (lambda (guard-k)
                      (with-exception-handler
                        (lambda (condition)
                          ((call/cc
                             (lambda (handler-k)
                               (guard-k
                                 (lambda ()
                                   (let ((var condition)
                                         (rr (lambda ()
                                               (handler-k
                                                 (lambda ()
                                                   (raise-continuable condition))))))
                                     dispatch)))))))
                        (lambda ()
                          (call-with-values
                            (lambda () e1 e2 ...)
                            (lambda args
                              (guard-k (lambda () (call/cc (lambda (vk) (apply vk args)))))))))))))))
          (_
           (syntax-violation 'guard "malformed guard expression" stx))))))
)

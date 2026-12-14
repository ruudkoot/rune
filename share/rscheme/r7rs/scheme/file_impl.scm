(define (call-with-input-file filename proc)
  (unless (procedure? proc)
    (error "call-with-input-file: expected procedure" proc))
  (let ((port (open-input-file filename)))
    (call-with-values
      (lambda () (proc port))
      (lambda results
        (close-input-port port)
        (apply values results)))))

(define (call-with-output-file filename proc)
  (unless (procedure? proc)
    (error "call-with-output-file: expected procedure" proc))
  (let ((port (open-output-file filename)))
    (call-with-values
      (lambda () (proc port))
      (lambda results
        (close-output-port port)
        (apply values results)))))

(define (with-input-from-file filename thunk)
  (unless (procedure? thunk)
    (error "with-input-from-file: expected thunk" thunk))
  (let ((port (open-input-file filename)))
    (call-with-values
      (lambda ()
        (parameterize ((current-input-port port))
          (thunk)))
      (lambda results
        (close-input-port port)
        (apply values results)))))

(define (with-output-to-file filename thunk)
  (unless (procedure? thunk)
    (error "with-output-to-file: expected thunk" thunk))
  (let ((port (open-output-file filename)))
    (call-with-values
      (lambda ()
        (parameterize ((current-output-port port))
          (thunk)))
      (lambda results
        (close-output-port port)
        (apply values results)))))

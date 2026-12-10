#!r6rs
(library (rnrs io simple (6))
  (export
    ;; Conditions (re-exported from (rnrs io ports))
    &i/o make-i/o-error i/o-error?
    &i/o-read make-i/o-read-error i/o-read-error?
    &i/o-write make-i/o-write-error i/o-write-error?
    &i/o-invalid-position make-i/o-invalid-position-error i/o-invalid-position-error?
    i/o-invalid-position-error-position
    &i/o-filename make-i/o-filename-error i/o-filename-error?
    i/o-filename-error-filename
    &i/o-file-protection make-i/o-file-protection-error i/o-file-protection-error?
    &i/o-file-is-read-only make-i/o-file-is-read-only-error i/o-file-is-read-only-error?
    &i/o-file-already-exists make-i/o-file-already-exists-error i/o-file-already-exists-error?
    &i/o-file-does-not-exist make-i/o-file-does-not-exist-error i/o-file-does-not-exist-error?
    &i/o-port make-i/o-port-error i/o-port-error?
    i/o-port-error-port
    &i/o-decoding make-i/o-decoding-error i/o-decoding-error?
    &i/o-encoding make-i/o-encoding-error i/o-encoding-error?
    i/o-encoding-error-char

    ;; Simple I/O procedures
    eof-object eof-object?
    call-with-input-file call-with-output-file
    input-port? output-port?
    current-input-port current-output-port current-error-port
    with-input-from-file with-output-to-file
    open-input-file open-output-file
    close-input-port close-output-port
    read-char peek-char read
    write-char newline display write)

  (import
    (rnrs base (6))
    (rnrs control (6))
    (rnrs conditions (6))
    (rnrs exceptions (6))
    (rnrs io ports (6)))

  (define (%raise-assert who msg . irritants)
    (raise
      (condition
        (make-assertion-violation)
        (make-who-condition who)
        (make-message-condition msg)
        (make-irritants-condition irritants))))

  (define %cur-in-stack '())
  (define %cur-out-stack '())

  (define (simple-current-input-port)
    (if (null? %cur-in-stack)
        (current-input-port)
        (car %cur-in-stack)))

  (define (simple-current-output-port)
    (if (null? %cur-out-stack)
        (current-output-port)
        (car %cur-out-stack)))

  (define (open-input-file filename)
    (unless (string? filename)
      (%raise-assert 'open-input-file "expected string filename" filename))
    (open-file-input-port filename (file-options) (buffer-mode block) (native-transcoder)))

  (define (open-output-file filename)
    (unless (string? filename)
      (%raise-assert 'open-output-file "expected string filename" filename))
    (open-file-output-port filename (file-options) (buffer-mode block) (native-transcoder)))

  (define (close-input-port p)
    (unless (input-port? p)
      (%raise-assert 'close-input-port "expected input port" p))
    (close-port p))

  (define (close-output-port p)
    (unless (output-port? p)
      (%raise-assert 'close-output-port "expected output port" p))
    (close-port p))

  (define (call-with-input-file filename proc)
    (unless (string? filename)
      (%raise-assert 'call-with-input-file "expected string filename" filename))
    (unless (procedure? proc)
      (%raise-assert 'call-with-input-file "expected procedure" proc))
    (call-with-port (open-input-file filename) proc))

  (define (call-with-output-file filename proc)
    (unless (string? filename)
      (%raise-assert 'call-with-output-file "expected string filename" filename))
    (unless (procedure? proc)
      (%raise-assert 'call-with-output-file "expected procedure" proc))
    (call-with-port (open-output-file filename) proc))

  (define (with-input-from-file filename thunk)
    (unless (string? filename)
      (%raise-assert 'with-input-from-file "expected string filename" filename))
    (unless (procedure? thunk)
      (%raise-assert 'with-input-from-file "expected thunk" thunk))
    (let ((p (open-input-file filename)))
      (dynamic-wind
        (lambda () (set! %cur-in-stack (cons p %cur-in-stack)))
        (lambda ()
          (call-with-values
            thunk
            (lambda vals
              (close-input-port p)
              (apply values vals))))
        (lambda () (set! %cur-in-stack (cdr %cur-in-stack))))))

  (define (with-output-to-file filename thunk)
    (unless (string? filename)
      (%raise-assert 'with-output-to-file "expected string filename" filename))
    (unless (procedure? thunk)
      (%raise-assert 'with-output-to-file "expected thunk" thunk))
    (let ((p (open-output-file filename)))
      (dynamic-wind
        (lambda () (set! %cur-out-stack (cons p %cur-out-stack)))
        (lambda ()
          (call-with-values
            thunk
            (lambda vals
              (close-output-port p)
              (apply values vals))))
        (lambda () (set! %cur-out-stack (cdr %cur-out-stack))))))

  (define read-char
    (case-lambda
      (() (get-char (simple-current-input-port)))
      ((p) (get-char p))))

  (define peek-char
    (case-lambda
      (() (lookahead-char (simple-current-input-port)))
      ((p) (lookahead-char p))))

  (define read
    (case-lambda
      (() (get-datum (simple-current-input-port)))
      ((p) (get-datum p))))

  (define write-char
    (case-lambda
      ((ch) (put-char (simple-current-output-port) ch))
      ((ch p) (put-char p ch))))

  (define newline
    (case-lambda
      (() (put-char (simple-current-output-port) #\newline))
      ((p) (put-char p #\newline))))

  (define (%display-to-port p obj)
    (define (in-ancestors? x anc)
      (let lp ((a anc))
        (cond
          ((null? a) #f)
          ((eq? x (car a)) #t)
          (else (lp (cdr a))))))
    (define (disp x anc)
      (cond
        ((string? x) (put-string p x))
        ((char? x) (put-char p x))
        ((pair? x)
         (if (in-ancestors? x anc)
             (put-string p "#<cycle>")
             (let ((anc2 (cons x anc)))
               (put-char p #\()
               (disp (car x) anc2)
               (let lp ((tl (cdr x)))
                 (cond
                   ((null? tl) (put-char p #\)))
                   ((pair? tl)
                    (if (in-ancestors? tl anc2)
                        (put-string p " . #<cycle>)")
                        (begin
                          (put-char p #\space)
                          (disp (car tl) (cons tl anc2))
                          (lp (cdr tl)))))
                   (else
                    (put-string p " . ")
                    (disp tl anc2)
                    (put-char p #\))))))))
        ((vector? x)
         (if (in-ancestors? x anc)
             (put-string p "#<cycle>")
             (let ((anc2 (cons x anc))
                   (len (vector-length x)))
               (put-string p "#(")
               (do ((i 0 (+ i 1)))
                   ((= i len))
                 (when (> i 0) (put-char p #\space))
                 (disp (vector-ref x i) anc2))
               (put-char p #\)))))
        (else (put-datum p x))))
    (disp obj '()))

  (define display
    (case-lambda
      ((obj) (%display-to-port (simple-current-output-port) obj))
      ((obj p) (%display-to-port p obj))))

  (define write
    (case-lambda
      ((obj) (put-datum (simple-current-output-port) obj))
      ((obj p) (put-datum p obj)))))

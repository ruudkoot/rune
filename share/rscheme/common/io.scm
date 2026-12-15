;;; Shared I/O wrappers and `read` for IEEE 1178-1990, R4RS, and R5RS.
;;; Requires core port primitives (`open-input-file`, `open-output-file`,
;;; `close-input-port`, `close-output-port`, `read-char`, `peek-char`,
;;; `eof-object?`, `current-input-port`, `input-port?`) in scope.

(define (call-with-input-file filename proc)
  (let ((port (open-input-file filename)))
    (let ((res (proc port)))
      (close-input-port port)
      res)))

(define (call-with-output-file filename proc)
  (let ((port (open-output-file filename)))
    (let ((res (proc port)))
      (close-output-port port)
      res)))

(define read
  (letrec ((delim?
             (lambda (ch)
               (or (eof-object? ch)
                   (char-whitespace? ch)
                   (char=? ch #\()
                   (char=? ch #\))
                   (char=? ch #\")
                   (char=? ch #\;)
                   (char=? ch #\')
                   (char=? ch #\`)
                   (char=? ch #\,))))
           (skip-line
             (lambda (port)
               (let ((c (read-char port)))
                 (if (or (eof-object? c) (char=? c #\newline))
                     #t
                     (skip-line port)))))
           (skip-ws
             (lambda (port)
               (let ((ch (peek-char port)))
                 (cond
                   ((eof-object? ch) ch)
                   ((char-whitespace? ch)
                    (read-char port)
                    (skip-ws port))
                   ((char=? ch #\;)
                    (read-char port)
                    (skip-line port)
                    (skip-ws port))
                   (else ch)))))
           (read-token
             (lambda (port init)
               (let loop ((acc init))
                 (let ((ch (peek-char port)))
                   (if (delim? ch)
                       (list->string (reverse acc))
                       (loop (cons (read-char port) acc)))))))
           (fold-str
             (lambda (s)
               (let ((n (string-length s)))
                 (let loop ((i (- n 1)) (acc '()))
                   (if (< i 0)
                       (list->string acc)
                       (loop (- i 1) (cons (char-downcase (string-ref s i)) acc)))))))
           (read-string
             (lambda (port)
               (read-char port)
               (let loop ((acc '()))
                 (let ((c (read-char port)))
                   (cond
                     ((eof-object? c)
                      (error "read: unterminated string literal"))
                     ((char=? c #\")
                      (list->string (reverse acc)))
                     ((char=? c #\\)
                      (let ((e (read-char port)))
                        (if (eof-object? e)
                            (error "read: unterminated string escape")
                            (loop (cons e acc)))))
                     (else
                      (loop (cons c acc))))))))
           (read-char-lit
             (lambda (port)
               (let ((c (read-char port)))
                 (if (eof-object? c)
                     (error "read: unexpected EOF in character literal")
                     (if (and (char-alphabetic? c)
                              (let ((nx (peek-char port)))
                                (and (not (eof-object? nx)) (char-alphabetic? nx))))
                         (let ((name (fold-str (read-token port (list c)))))
                           (cond
                             ((string=? name "space") #\space)
                             ((string=? name "newline") #\newline)
                             (else (error "read: unknown character name" name))))
                         c)))))
           (read-sharp
             (lambda (port)
               (read-char port)
               (let ((c (peek-char port)))
                 (cond
                   ((eof-object? c)
                    (error "read: unexpected EOF after #"))
                   ((char=? c #\()
                    (read-char port)
                    (let loop ((acc '()))
                      (let ((nx (skip-ws port)))
                        (cond
                          ((eof-object? nx)
                           (error "read: unterminated vector literal"))
                          ((char=? nx #\))
                           (read-char port)
                           (list->vector (reverse acc)))
                          (else
                           (let ((elem (read-datum port)))
                             (if (eof-object? elem)
                                 (error "read: unexpected EOF in vector literal")
                                 (loop (cons elem acc)))))))))
                   ((char=? c #\\)
                    (read-char port)
                    (read-char-lit port))
                   ((or (char-ci=? c #\t) (char-ci=? c #\f))
                    (let ((tok (fold-str (read-token port '()))))
                      (cond
                        ((string=? tok "t") #t)
                        ((string=? tok "f") #f)
                        (else (error "read: invalid # syntax" tok)))))
                   ((or (char-ci=? c #\b) (char-ci=? c #\o) (char-ci=? c #\d)
                        (char-ci=? c #\x) (char-ci=? c #\e) (char-ci=? c #\i))
                    (let* ((tok (read-token port (list #\#)))
                           (num (string->number tok)))
                      (if num num (error "read: invalid numeric literal" tok))))
                   (else
                    (error "read: unsupported # syntax" c))))))
           (read-list
             (lambda (port)
               (read-char port)
               (let loop ((acc '()))
                 (let ((nx (skip-ws port)))
                   (cond
                     ((eof-object? nx)
                      (error "read: unterminated list"))
                     ((char=? nx #\))
                      (read-char port)
                      (reverse acc))
                     (else
                      (let ((item (read-datum-or-dot port)))
                        (if (eq? item dot-sentinel)
                            (if (null? acc)
                                (error "read: unexpected dot at start of list")
                                (let ((tail (read-datum port)))
                                  (if (eof-object? tail)
                                      (error "read: unexpected EOF after dot")
                                      (let ((endc (skip-ws port)))
                                        (if (and (char? endc) (char=? endc #\)))
                                            (begin
                                              (read-char port)
                                              (append (reverse acc) tail))
                                            (error "read: expected ) after dotted tail"))))))
                            (loop (cons item acc))))))))))
           (dot-sentinel (list 'dot))
           (read-datum-or-dot
             (lambda (port)
               (let ((ch (skip-ws port)))
                 (cond
                   ((eof-object? ch) ch)
                   ((char=? ch #\() (read-list port))
                   ((char=? ch #\))
                    (read-char port)
                    (error "read: unexpected )"))
                   ((char=? ch #\") (read-string port))
                   ((char=? ch #\')
                    (read-char port)
                    (list 'quote (read-datum port)))
                   ((char=? ch #\`)
                    (read-char port)
                    (list 'quasiquote (read-datum port)))
                   ((char=? ch #\,)
                    (read-char port)
                    (if (and (char? (peek-char port)) (char=? (peek-char port) #\@))
                        (begin
                          (read-char port)
                          (list 'unquote-splicing (read-datum port)))
                        (list 'unquote (read-datum port))))
                   ((char=? ch #\#) (read-sharp port))
                   (else
                    (let ((tok (read-token port '())))
                      (if (string=? tok ".")
                          dot-sentinel
                          (let ((num (string->number tok)))
                            (if num
                                num
                                (string->symbol (fold-str tok)))))))))))
           (read-datum
             (lambda (port)
               (let ((res (read-datum-or-dot port)))
                 (if (eq? res dot-sentinel)
                     (error "read: unexpected dot outside list")
                     res)))))
    (lambda rest
      (let ((port (cond
                    ((null? rest) (current-input-port))
                    ((null? (cdr rest)) (car rest))
                    (else (error "read: expected 0 or 1 arguments" rest)))))
        (if (not (input-port? port))
            (error "read: expected input port" port)
            (read-datum port))))))

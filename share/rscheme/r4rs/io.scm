;;; R4RS I/O wrappers (`--language=r4rs`, omitted in `--language=ieee`).
;;; Requires `open-input-file`, `open-output-file`, `close-input-port`,
;;; `close-output-port`, `current-input-port`, `current-output-port`,
;;; `%set-current-input-port!`, `%set-current-output-port!`,
;;; `%transcript-on`, `%transcript-off` in scope.

(define (with-input-from-file filename thunk)
  (let ((old (current-input-port))
        (port (open-input-file filename)))
    (%set-current-input-port! port)
    (let ((res (thunk)))
      (%set-current-input-port! old)
      (close-input-port port)
      res)))

(define (with-output-to-file filename thunk)
  (let ((old (current-output-port))
        (port (open-output-file filename)))
    (%set-current-output-port! port)
    (let ((res (thunk)))
      (%set-current-output-port! old)
      (close-output-port port)
      res)))

(define (transcript-on filename)
  (%transcript-on filename))

(define (transcript-off)
  (%transcript-off))

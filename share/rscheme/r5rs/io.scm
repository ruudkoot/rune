;;; R5RS I/O wrappers (`--language=r5rs`, R5RS 6.6).
;;;
;;; Requires `open-input-file`, `open-output-file`, `close-input-port`,
;;; `close-output-port`, `current-input-port`, `current-output-port`,
;;; `%set-current-input-port!`, `%set-current-output-port!`,
;;; `%transcript-on`, `%transcript-off` in scope once exposed by
;;; `ScmUnits` / `ScmExpand`.

(define (with-input-from-file filename thunk)
  (let ((old (current-input-port))
        (port (open-input-file filename)))
    (%set-current-input-port! port)
    (call-with-values thunk
      (lambda vals
        (%set-current-input-port! old)
        (close-input-port port)
        (apply values vals)))))

(define (with-output-to-file filename thunk)
  (let ((old (current-output-port))
        (port (open-output-file filename)))
    (%set-current-output-port! port)
    (call-with-values thunk
      (lambda vals
        (%set-current-output-port! old)
        (close-output-port port)
        (apply values vals)))))

(define (transcript-on filename)
  (%transcript-on filename))

(define (transcript-off)
  (%transcript-off))

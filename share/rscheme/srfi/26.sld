(define-library (srfi 26)
  (export cut cute)
  (import (scheme base))
  (begin
    (define-syntax %srfi-26-cut
      (syntax-rules (<> <...>)
        ((_ e? (params ...) (args ...))
         (lambda (params ...) (args ...)))
        ((_ e? (params ...) (args ...) <...>)
         (lambda (params ... . xs) (apply args ... xs)))
        ((_ e? (params ...) (args ...) <...> . rest)
         (syntax-error "cut/cute: <...> must be the last slot"))
        ((_ e? (params ...) (args ...) <> . rest)
         (%srfi-26-cut e? (params ... x) (args ... x) . rest))
        ((_ #t (params ...) (args ...) expr . rest)
         (let ((v expr))
           (%srfi-26-cut #t (params ...) (args ... v) . rest)))
        ((_ #f (params ...) (args ...) expr . rest)
         (%srfi-26-cut #f (params ...) (args ... expr) . rest))))

    (define-syntax cut
      (syntax-rules ()
        ((_ slot1 slot ...)
         (%srfi-26-cut #f () () slot1 slot ...))))

    (define-syntax cute
      (syntax-rules ()
        ((_ slot1 slot ...)
         (%srfi-26-cut #t () () slot1 slot ...))))))

(define-library (scheme process-context)
  (export command-line
          emergency-exit
          exit
          get-environment-variable
          get-environment-variables)
  (import (scheme base)
          (scheme case-lambda))
  (cond-expand
    ((library (rscheme process-context))
     (import (rscheme process-context)))
    (else
     (begin
       (define (command-line)
         (error "command-line: requires (rscheme process-context) runtime primitive"))
       (define emergency-exit
         (case-lambda
           (() (error "emergency-exit: requires (rscheme process-context) runtime primitive"))
           ((obj) (error "emergency-exit: requires (rscheme process-context) runtime primitive" obj))))
       (define exit
         (case-lambda
           (() (error "exit: requires (rscheme process-context) runtime primitive"))
           ((obj) (error "exit: requires (rscheme process-context) runtime primitive" obj))))
       (define (get-environment-variable name)
         (unless (string? name)
           (error "get-environment-variable: expected string" name))
         (error "get-environment-variable: requires (rscheme process-context) runtime primitive" name))
       (define (get-environment-variables)
         (error "get-environment-variables: requires (rscheme process-context) runtime primitive"))))))

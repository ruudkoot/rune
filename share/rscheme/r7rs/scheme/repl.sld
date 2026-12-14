(define-library (scheme repl)
  (export interaction-environment)
  (import (scheme base))
  (cond-expand
    ((library (rscheme repl))
     (import (rscheme repl)))
    (else
     (begin
       (define (interaction-environment)
         (error "interaction-environment: requires (rscheme repl) runtime support"))))))

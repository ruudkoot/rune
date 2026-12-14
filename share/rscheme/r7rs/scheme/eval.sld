(define-library (scheme eval)
  (export environment eval)
  (import (scheme base))
  (cond-expand
    ((library (rscheme eval))
     (import (rscheme eval)))
    (else
     (begin
       (define (environment . import-sets)
         (error "environment: requires (rscheme eval) runtime support" import-sets))
       (define (eval expr env)
         (error "eval: requires (rscheme eval) runtime support" expr env))))))

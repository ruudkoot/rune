;;; R5RS Control & Promise Support (`--language=r5rs`, R5RS 4.2.5, 6.4, 7.3).
;;;
;;; Provides first-class `values` (multi-value return procedure over
;;; `call-with-current-continuation` and `apply`) and R5RS 7.3 memoizing,
;;; re-entrant `delay` / `force` (`%make-promise`, `delay`, `force`).
;;;
;;; `call-with-values`, `dynamic-wind`, and `call/cc` are provided natively
;;; by `ScmExpand` / `ScmCore` / `ScmControl` in `--language=r5rs`, and
;;; `call-with-current-continuation` is provided by `common/control.scm`.

(define (values . things)
  (call-with-current-continuation
    (lambda (cont) (apply cont things))))

(define (%make-promise proc)
  (let ((result-ready? #f)
        (result #f))
    (lambda ()
      (if result-ready?
          result
          (let ((x (proc)))
            (if result-ready?
                result
                (begin
                  (set! result-ready? #t)
                  (set! result x)
                  result)))))))

(define-syntax delay
  (syntax-rules ()
    ((delay expression)
     (%make-promise (lambda () expression)))))

(define (force object)
  (object))

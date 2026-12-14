;;; Clinger r7rs-benchmarks: earley (Earley parser on ambiguous grammar)
(import (scheme base) (scheme cxr) (scheme write))

(define (make-parser grammar lexer)
  (define (nullable? sym) #f)
  (define (nonterminals grammar) (map car grammar))
  (define (rules-for nt grammar)
    (let ((p (assoc nt grammar)))
      (if p (cdr p) '())))

  (define (parse input)
    (let* ((tokens (lexer input))
           (n (length tokens))
           (tok-vec (list->vector tokens))
           (states (make-vector (+ n 1) '())))
      (define (add-state! idx st)
        (let ((cur (vector-ref states idx)))
          (if (member st cur)
              #f
              (begin
                (vector-set! states idx (cons st cur))
                #t))))
      (define (process-state! idx st)
        (let ((lhs (car st))
              (rhs (cadr st))
              (dot (caddr st))
              (orig (car (cdddr st))))
          (if (< dot (length rhs))
              (let ((next (list-ref rhs dot)))
                (if (assoc next grammar)
                    ;; predictor
                    (for-each
                     (lambda (prod)
                       (let ((ns (list next prod 0 idx)))
                         (when (add-state! idx ns)
                           (process-state! idx ns))))
                     (rules-for next grammar))
                    ;; scanner
                    (when (and (< idx n) (eq? next (vector-ref tok-vec idx)))
                      (add-state! (+ idx 1) (list lhs rhs (+ dot 1) orig)))))
              ;; completer
              (for-each
               (lambda (pst)
                 (let ((plhs (car pst))
                       (prhs (cadr pst))
                       (pdot (caddr pst))
                       (porig (car (cdddr pst))))
                   (when (and (< pdot (length prhs))
                              (eq? (list-ref prhs pdot) lhs))
                     (let ((ns (list plhs prhs (+ pdot 1) porig)))
                       (when (add-state! idx ns)
                         (process-state! idx ns))))))
               (vector-ref states orig)))))

      ;; seed start symbol
      (let ((start (caar grammar)))
        (for-each
         (lambda (prod)
           (add-state! 0 (list start prod 0 0)))
         (rules-for start grammar))
        (let loop ((i 0))
          (when (<= i n)
            (let inner ((seen '()))
              (let ((cur (vector-ref states i)))
                (let ((todo (let filter-todo ((xs cur) (acc '()))
                              (cond ((null? xs) acc)
                                    ((member (car xs) seen) (filter-todo (cdr xs) acc))
                                    (else (filter-todo (cdr xs) (cons (car xs) acc)))))))
                  (unless (null? todo)
                    (for-each (lambda (st) (process-state! i st)) todo)
                    (inner (append todo seen))))))
            (loop (+ i 1))))
        (let loop-sum ((i 0) (tot 0))
          (if (> i n)
              tot
              (loop-sum (+ i 1) (+ tot (length (vector-ref states i)))))))))
  parse)

(define grammar
  '((S (S S) (a))
    (T (a))))

(define (run-n k acc)
  (let ((p (make-parser grammar (lambda (xs) xs)))
        (in '(a a a a a a a a a a a a)))
    (if (<= k 0)
        acc
        (run-n (- k 1) (+ acc (p in))))))

(let ((res (run-n 10 0)))
  (display "earley=")
  (display res)
  (newline))

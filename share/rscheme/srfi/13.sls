#!r6rs
(library (srfi 13)
  (export
    let-string-start+end
    string-null? string-every string-any
    make-string string string-tabulate
    string->list reverse-list->string string-join
    string-length string-ref string-copy substring/shared string-copy!
    string-take string-take-right string-drop string-drop-right
    string-pad string-pad-right string-trim string-trim-right string-trim-both
    string-set! string-fill!
    string-compare string-compare-ci
    string= string<> string< string> string<= string>=
    string-ci= string-ci<> string-ci< string-ci> string-ci<= string-ci>=
    string-hash string-hash-ci
    string-prefix-length string-prefix-length-ci
    string-suffix-length string-suffix-length-ci
    string-prefix? string-prefix-ci? string-suffix? string-suffix-ci?
    string-index string-index-right string-skip string-skip-right string-count
    string-contains string-contains-ci
    string-titlecase string-titlecase!
    string-upcase string-upcase! string-downcase string-downcase!
    string-reverse string-reverse!
    string-append string-concatenate string-concatenate/shared
    string-append/shared string-concatenate-reverse string-concatenate-reverse/shared
    string-map string-map! string-fold string-fold-right
    string-unfold string-unfold-right
    string-for-each string-for-each-index
    xsubstring string-xcopy!
    string-replace string-tokenize
    string-filter string-delete
    string-parse-start+end string-parse-final-start+end
    check-substring-spec substring-spec-ok?
    make-kmp-restart-vector kmp-step string-kmp-partial-search)
  (import (rename (except (rnrs base (6)) string-copy string->list)
                  (string-for-each %r5rs-string-for-each))
          (rnrs control (6))
          (except (rnrs unicode (6)) string-upcase string-downcase string-titlecase)
          (except (rnrs mutable-strings (6)) string-fill!)
          (only (rnrs r5rs (6)) modulo)
          (srfi 14))

  (define (%srfi-error msg . args)
    (apply assertion-violation 'srfi-13 msg args))

  (define %char-titlecase char-titlecase)

  (define (%r5rs-string-map proc . strs)
    (apply list->string
           (apply map proc (map (lambda (s) (string->list s)) strs))))

;;; SRFI-13: String Library
;;; Expects:
;;;   %srfi-error, %char-titlecase, %r5rs-string-copy, %r5rs-string->list,
;;;   %r5rs-string-fill!, %r5rs-string-upcase, %r5rs-string-downcase,
;;;   %r5rs-string-map, %r5rs-string-for-each, and (srfi 14) imported.

(define (%s-check who s)
  (if (string? s)
      s
      (%srfi-error "expected string" who s)))

(define (%idx-check who s start end)
  (let ((len (string-length s)))
    (unless (and (integer? start) (exact? start) (<= 0 start len))
      (%srfi-error "start index out of range" who s start))
    (unless (and (integer? end) (exact? end) (<= start end len))
      (%srfi-error "end index out of range" who s start end))))

(define (%->char-pred who x)
  (cond
    ((char? x) (lambda (c) (char=? c x)))
    ((char-set? x) (lambda (c) (char-set-contains? x c)))
    ((procedure? x) x)
    (else (%srfi-error "expected char, char-set, or predicate" who x))))

(define (string-parse-start+end proc s args)
  (%s-check proc s)
  (let ((len (string-length s)))
    (if (null? args)
        (values '() 0 len)
        (let ((start (car args))
              (tail (cdr args)))
          (unless (and (integer? start) (exact? start) (<= 0 start len))
            (%srfi-error "start index out of range" proc s start))
          (if (null? tail)
              (values '() start len)
              (let ((end (car tail))
                    (rest (cdr tail)))
                (unless (and (integer? end) (exact? end) (<= start end len))
                  (%srfi-error "end index out of range" proc s start end))
                (values rest start end)))))))

(define (string-parse-final-start+end proc s args)
  (call-with-values
    (lambda () (string-parse-start+end proc s args))
    (lambda (rest start end)
      (unless (null? rest)
        (%srfi-error "too many arguments" proc rest))
      (values start end))))

(define-syntax let-string-start+end
  (syntax-rules ()
    ((let-string-start+end (start end) proc s args body ...)
     (call-with-values
       (lambda () (string-parse-final-start+end proc s args))
       (lambda (start end) body ...)))
    ((let-string-start+end (start end rest) proc s args body ...)
     (call-with-values
       (lambda () (string-parse-start+end proc s args))
       (lambda (rest start end) body ...)))))

(define (check-substring-spec proc s start end)
  (%s-check proc s)
  (%idx-check proc s start end))

(define (substring-spec-ok? s start end)
  (and (string? s)
       (integer? start) (exact? start)
       (integer? end) (exact? end)
       (<= 0 start end (string-length s))))

;;; ---- Predicates ----

(define (string-null? s)
  (%s-check 'string-null? s)
  (= (string-length s) 0))

(define (string-every criterion s . args)
  (let ((pred (%->char-pred 'string-every criterion)))
    (let-string-start+end (start end) 'string-every s args
      (if (= start end)
          #t
          (let loop ((i start))
            (if (= (+ i 1) end)
                (pred (string-ref s i))
                (and (pred (string-ref s i))
                     (loop (+ i 1)))))))))

(define (string-any criterion s . args)
  (let ((pred (%->char-pred 'string-any criterion)))
    (let-string-start+end (start end) 'string-any s args
      (let loop ((i start))
        (if (= i end)
            #f
            (or (pred (string-ref s i))
                (loop (+ i 1))))))))

;;; ---- Constructors & Conversion ----

(define (string-tabulate proc len)
  (unless (and (integer? len) (exact? len) (>= len 0))
    (%srfi-error "expected non-negative exact integer" 'string-tabulate len))
  (let ((s (make-string len #\space)))
    (let loop ((i 0))
      (if (= i len)
          s
          (begin
            (string-set! s i (proc i))
            (loop (+ i 1)))))))

(define (reverse-list->string char-list)
  (let* ((len (length char-list))
         (s (make-string len #\space)))
    (let loop ((xs char-list) (i (- len 1)))
      (if (null? xs)
          s
          (begin
            (string-set! s i (car xs))
            (loop (cdr xs) (- i 1)))))))

(define string-join
  (case-lambda
    ((strs) (string-join strs " " 'infix))
    ((strs delim) (string-join strs delim 'infix))
    ((strs delim grammar)
     (%s-check 'string-join delim)
     (let ((empty-result
            (case grammar
              ((infix prefix suffix) "")
              ((strict-infix)
               (%srfi-error "strict-infix grammar requires non-empty list" 'string-join))
              (else (%srfi-error "invalid string-join grammar" 'string-join grammar)))))
       (if (null? strs)
           empty-result
           (let ((parts
                  (let loop ((xs (cdr strs)) (acc (list (%s-check 'string-join (car strs)))))
                    (if (null? xs)
                        (reverse acc)
                        (loop (cdr xs)
                              (cons (%s-check 'string-join (car xs))
                                    (cons delim acc)))))))
             (case grammar
               ((infix strict-infix) (apply string-append parts))
               ((prefix) (apply string-append (cons delim parts)))
               ((suffix) (apply string-append (append parts (list delim)))))))))))

;;; ---- Selection & Modification ----

(define (substring/shared s start . args)
  (%s-check 'substring/shared s)
  (let ((end (if (null? args)
                 (string-length s)
                 (if (null? (cdr args))
                     (car args)
                     (%srfi-error "too many arguments" 'substring/shared args)))))
    (%idx-check 'substring/shared s start end)
    (if (and (= start 0) (= end (string-length s)))
        s
        (substring s start end))))

(define (string-take s n)
  (%s-check 'string-take s)
  (%idx-check 'string-take s 0 n)
  (substring s 0 n))

(define (string-take-right s n)
  (%s-check 'string-take-right s)
  (let ((len (string-length s)))
    (%idx-check 'string-take-right s 0 n)
    (substring s (- len n) len)))

(define (string-drop s n)
  (%s-check 'string-drop s)
  (let ((len (string-length s)))
    (%idx-check 'string-drop s 0 n)
    (substring s n len)))

(define (string-drop-right s n)
  (%s-check 'string-drop-right s)
  (let ((len (string-length s)))
    (%idx-check 'string-drop-right s 0 n)
    (substring s 0 (- len n))))

(define (string-pad s len . args)
  (%s-check 'string-pad s)
  (unless (and (integer? len) (exact? len) (>= len 0))
    (%srfi-error "expected non-negative exact integer" 'string-pad len))
  (let* ((pad-ch (if (null? args) #\space (car args)))
         (s-args (if (null? args) '() (cdr args))))
    (unless (char? pad-ch) (%srfi-error "expected char" 'string-pad pad-ch))
    (let-string-start+end (start end) 'string-pad s s-args
      (let ((slen (- end start)))
        (cond
          ((= slen len) (substring s start end))
          ((> slen len) (substring s (- end len) end))
          (else
           (let ((res (make-string len pad-ch))
                 (off (- len slen)))
             (string-copy! res off s start end)
             res)))))))

(define (string-pad-right s len . args)
  (%s-check 'string-pad-right s)
  (unless (and (integer? len) (exact? len) (>= len 0))
    (%srfi-error "expected non-negative exact integer" 'string-pad-right len))
  (let* ((pad-ch (if (null? args) #\space (car args)))
         (s-args (if (null? args) '() (cdr args))))
    (unless (char? pad-ch) (%srfi-error "expected char" 'string-pad-right pad-ch))
    (let-string-start+end (start end) 'string-pad-right s s-args
      (let ((slen (- end start)))
        (cond
          ((= slen len) (substring s start end))
          ((> slen len) (substring s start (+ start len)))
          (else
           (let ((res (make-string len pad-ch)))
             (string-copy! res 0 s start end)
             res)))))))

(define (string-trim s . args)
  (%s-check 'string-trim s)
  (let* ((crit (if (null? args) char-set:whitespace (car args)))
         (s-args (if (null? args) '() (cdr args)))
         (pred (%->char-pred 'string-trim crit)))
    (let-string-start+end (start end) 'string-trim s s-args
      (let loop ((i start))
        (if (or (= i end) (not (pred (string-ref s i))))
            (substring s i end)
            (loop (+ i 1)))))))

(define (string-trim-right s . args)
  (%s-check 'string-trim-right s)
  (let* ((crit (if (null? args) char-set:whitespace (car args)))
         (s-args (if (null? args) '() (cdr args)))
         (pred (%->char-pred 'string-trim-right crit)))
    (let-string-start+end (start end) 'string-trim-right s s-args
      (let loop ((i end))
        (if (or (= i start) (not (pred (string-ref s (- i 1)))))
            (substring s start i)
            (loop (- i 1)))))))

(define (string-trim-both s . args)
  (%s-check 'string-trim-both s)
  (let* ((crit (if (null? args) char-set:whitespace (car args)))
         (s-args (if (null? args) '() (cdr args)))
         (pred (%->char-pred 'string-trim-both crit)))
    (let-string-start+end (start end) 'string-trim-both s s-args
      (let loop1 ((i start))
        (if (or (= i end) (not (pred (string-ref s i))))
            (let loop2 ((j end))
              (if (or (= j i) (not (pred (string-ref s (- j 1)))))
                  (substring s i j)
                  (loop2 (- j 1))))
            (loop1 (+ i 1)))))))

;;; ---- Comparison ----

(define (%parse-two-str-bounds who s1 s2 args)
  (call-with-values
    (lambda () (string-parse-start+end who s1 args))
    (lambda (rest1 start1 end1)
      (call-with-values
        (lambda () (string-parse-final-start+end who s2 rest1))
        (lambda (start2 end2)
          (values start1 end1 start2 end2))))))

(define (%str-cmp who s1 s2 proc< proc= proc> args char-cmp)
  (call-with-values
    (lambda () (%parse-two-str-bounds who s1 s2 args))
    (lambda (start1 end1 start2 end2)
      (let ((len1 (- end1 start1))
            (len2 (- end2 start2)))
        (let ((n (if (< len1 len2) len1 len2)))
          (let loop ((k 0))
            (if (= k n)
                (cond
                  ((< len1 len2) (proc< (+ start1 k)))
                  ((> len1 len2) (proc> (+ start1 k)))
                  (else (proc= (+ start1 k))))
                (let ((c1 (string-ref s1 (+ start1 k)))
                      (c2 (string-ref s2 (+ start2 k))))
                  (let ((d (char-cmp c1 c2)))
                    (cond
                      ((< d 0) (proc< (+ start1 k)))
                      ((> d 0) (proc> (+ start1 k)))
                      (else (loop (+ k 1)))))))))))))

(define (%cmp-char-cs c1 c2)
  (- (char->integer c1) (char->integer c2)))

(define (%cmp-char-ci c1 c2)
  (- (char->integer (char-downcase (char-foldcase c1)))
     (char->integer (char-downcase (char-foldcase c2)))))

(define (string-compare s1 s2 proc< proc= proc> . args)
  (%str-cmp 'string-compare s1 s2 proc< proc= proc> args %cmp-char-cs))

(define (string-compare-ci s1 s2 proc< proc= proc> . args)
  (%str-cmp 'string-compare-ci s1 s2 proc< proc= proc> args %cmp-char-ci))

(define (%k-t _) #t)
(define (%k-f _) #f)

(define (string= s1 s2 . args)
  (%str-cmp 'string= s1 s2 %k-f %k-t %k-f args %cmp-char-cs))
(define (string<> s1 s2 . args)
  (%str-cmp 'string<> s1 s2 %k-t %k-f %k-t args %cmp-char-cs))
(define (string< s1 s2 . args)
  (%str-cmp 'string< s1 s2 %k-t %k-f %k-f args %cmp-char-cs))
(define (string> s1 s2 . args)
  (%str-cmp 'string> s1 s2 %k-f %k-f %k-t args %cmp-char-cs))
(define (string<= s1 s2 . args)
  (%str-cmp 'string<= s1 s2 %k-t %k-t %k-f args %cmp-char-cs))
(define (string>= s1 s2 . args)
  (%str-cmp 'string>= s1 s2 %k-f %k-t %k-t args %cmp-char-cs))

(define (string-ci= s1 s2 . args)
  (%str-cmp 'string-ci= s1 s2 %k-f %k-t %k-f args %cmp-char-ci))
(define (string-ci<> s1 s2 . args)
  (%str-cmp 'string-ci<> s1 s2 %k-t %k-f %k-t args %cmp-char-ci))
(define (string-ci< s1 s2 . args)
  (%str-cmp 'string-ci< s1 s2 %k-t %k-f %k-f args %cmp-char-ci))
(define (string-ci> s1 s2 . args)
  (%str-cmp 'string-ci> s1 s2 %k-f %k-f %k-t args %cmp-char-ci))
(define (string-ci<= s1 s2 . args)
  (%str-cmp 'string-ci<= s1 s2 %k-t %k-t %k-f args %cmp-char-ci))
(define (string-ci>= s1 s2 . args)
  (%str-cmp 'string-ci>= s1 s2 %k-f %k-t %k-t args %cmp-char-ci))

(define (string-hash s . args)
  (%s-check 'string-hash s)
  (let* ((bound (if (null? args) 0 (car args)))
         (s-args (if (null? args) '() (cdr args))))
    (unless (and (integer? bound) (exact? bound) (>= bound 0))
      (%srfi-error "expected non-negative exact integer bound" 'string-hash bound))
    (let-string-start+end (start end) 'string-hash s s-args
      (let ((b (if (= bound 0) 536870912 bound)))
        (let loop ((i start) (h 0))
          (if (= i end)
              (modulo h b)
              (loop (+ i 1)
                    (modulo (+ (* h 33) (char->integer (string-ref s i)) 1) 536870911))))))))

(define (string-hash-ci s . args)
  (%s-check 'string-hash-ci s)
  (let* ((bound (if (null? args) 0 (car args)))
         (s-args (if (null? args) '() (cdr args))))
    (unless (and (integer? bound) (exact? bound) (>= bound 0))
      (%srfi-error "expected non-negative exact integer bound" 'string-hash-ci bound))
    (let-string-start+end (start end) 'string-hash-ci s s-args
      (let ((b (if (= bound 0) 536870912 bound)))
        (let loop ((i start) (h 0))
          (if (= i end)
              (modulo h b)
              (loop (+ i 1)
                    (modulo (+ (* h 33)
                               (char->integer (char-downcase (char-foldcase (string-ref s i))))
                               1)
                            536870911))))))))

;;; ---- Prefixes & Suffixes ----

(define (%prefix-len s1 start1 end1 s2 start2 end2 char-eq?)
  (let ((n (let ((a (- end1 start1)) (b (- end2 start2))) (if (< a b) a b))))
    (let loop ((k 0))
      (if (or (= k n)
              (not (char-eq? (string-ref s1 (+ start1 k))
                             (string-ref s2 (+ start2 k)))))
          k
          (loop (+ k 1))))))

(define (%suffix-len s1 start1 end1 s2 start2 end2 char-eq?)
  (let ((n (let ((a (- end1 start1)) (b (- end2 start2))) (if (< a b) a b))))
    (let loop ((k 0))
      (if (or (= k n)
              (not (char-eq? (string-ref s1 (- end1 1 k))
                             (string-ref s2 (- end2 1 k)))))
          k
          (loop (+ k 1))))))

(define (%char-ci=? a b) (= (%cmp-char-ci a b) 0))

(define (string-prefix-length s1 s2 . args)
  (call-with-values
    (lambda () (%parse-two-str-bounds 'string-prefix-length s1 s2 args))
    (lambda (a1 b1 a2 b2) (%prefix-len s1 a1 b1 s2 a2 b2 char=?))))

(define (string-prefix-length-ci s1 s2 . args)
  (call-with-values
    (lambda () (%parse-two-str-bounds 'string-prefix-length-ci s1 s2 args))
    (lambda (a1 b1 a2 b2) (%prefix-len s1 a1 b1 s2 a2 b2 %char-ci=?))))

(define (string-suffix-length s1 s2 . args)
  (call-with-values
    (lambda () (%parse-two-str-bounds 'string-suffix-length s1 s2 args))
    (lambda (a1 b1 a2 b2) (%suffix-len s1 a1 b1 s2 a2 b2 char=?))))

(define (string-suffix-length-ci s1 s2 . args)
  (call-with-values
    (lambda () (%parse-two-str-bounds 'string-suffix-length-ci s1 s2 args))
    (lambda (a1 b1 a2 b2) (%suffix-len s1 a1 b1 s2 a2 b2 %char-ci=?))))

(define (string-prefix? s1 s2 . args)
  (call-with-values
    (lambda () (%parse-two-str-bounds 'string-prefix? s1 s2 args))
    (lambda (a1 b1 a2 b2)
      (let ((n1 (- b1 a1)))
        (and (<= n1 (- b2 a2))
             (= (%prefix-len s1 a1 b1 s2 a2 b2 char=?) n1))))))

(define (string-prefix-ci? s1 s2 . args)
  (call-with-values
    (lambda () (%parse-two-str-bounds 'string-prefix-ci? s1 s2 args))
    (lambda (a1 b1 a2 b2)
      (let ((n1 (- b1 a1)))
        (and (<= n1 (- b2 a2))
             (= (%prefix-len s1 a1 b1 s2 a2 b2 %char-ci=?) n1))))))

(define (string-suffix? s1 s2 . args)
  (call-with-values
    (lambda () (%parse-two-str-bounds 'string-suffix? s1 s2 args))
    (lambda (a1 b1 a2 b2)
      (let ((n1 (- b1 a1)))
        (and (<= n1 (- b2 a2))
             (= (%suffix-len s1 a1 b1 s2 a2 b2 char=?) n1))))))

(define (string-suffix-ci? s1 s2 . args)
  (call-with-values
    (lambda () (%parse-two-str-bounds 'string-suffix-ci? s1 s2 args))
    (lambda (a1 b1 a2 b2)
      (let ((n1 (- b1 a1)))
        (and (<= n1 (- b2 a2))
             (= (%suffix-len s1 a1 b1 s2 a2 b2 %char-ci=?) n1))))))

;;; ---- Searching & KMP ----

(define (string-index s criterion . args)
  (let ((pred (%->char-pred 'string-index criterion)))
    (let-string-start+end (start end) 'string-index s args
      (let loop ((i start))
        (cond
          ((= i end) #f)
          ((pred (string-ref s i)) i)
          (else (loop (+ i 1))))))))

(define (string-index-right s criterion . args)
  (let ((pred (%->char-pred 'string-index-right criterion)))
    (let-string-start+end (start end) 'string-index-right s args
      (let loop ((i (- end 1)))
        (cond
          ((< i start) #f)
          ((pred (string-ref s i)) i)
          (else (loop (- i 1))))))))

(define (string-skip s criterion . args)
  (let ((pred (%->char-pred 'string-skip criterion)))
    (let-string-start+end (start end) 'string-skip s args
      (let loop ((i start))
        (cond
          ((= i end) #f)
          ((not (pred (string-ref s i))) i)
          (else (loop (+ i 1))))))))

(define (string-skip-right s criterion . args)
  (let ((pred (%->char-pred 'string-skip-right criterion)))
    (let-string-start+end (start end) 'string-skip-right s args
      (let loop ((i (- end 1)))
        (cond
          ((< i start) #f)
          ((not (pred (string-ref s i))) i)
          (else (loop (- i 1))))))))

(define (string-count s criterion . args)
  (let ((pred (%->char-pred 'string-count criterion)))
    (let-string-start+end (start end) 'string-count s args
      (let loop ((i start) (cnt 0))
        (if (= i end)
            cnt
            (loop (+ i 1)
                  (if (pred (string-ref s i)) (+ cnt 1) cnt)))))))

(define (make-kmp-restart-vector pat . args)
  (let ((c= (if (null? args) char=? (car args)))
        (p-args (if (null? args) '() (cdr args))))
    (let-string-start+end (start end) 'make-kmp-restart-vector pat p-args
      (let* ((plen (- end start))
             (rv (make-vector plen -1)))
        (when (> plen 0)
          (let loop ((i 0) (j -1))
            (when (< (+ i 1) plen)
              (let inner ((j j))
                (if (and (>= j 0)
                         (not (c= (string-ref pat (+ start i))
                                  (string-ref pat (+ start j)))))
                    (inner (vector-ref rv j))
                    (let ((ni (+ i 1))
                          (nj (+ j 1)))
                      (if (c= (string-ref pat (+ start ni))
                              (string-ref pat (+ start nj)))
                          (vector-set! rv ni (vector-ref rv nj))
                          (vector-set! rv ni nj))
                      (loop ni nj)))))))
        rv))))

(define (kmp-step pat rv c i c= p-start)
  (let loop ((i i))
    (cond
      ((c= c (string-ref pat (+ p-start i))) (+ i 1))
      ((<= i 0) 0)
      (else (loop (vector-ref rv i))))))

(define (string-kmp-partial-search pat rv s i . args)
  (let* ((c= (if (null? args) char=? (car args)))
         (rest0 (if (null? args) '() (cdr args)))
         (p-start (if (null? rest0) 0 (car rest0)))
         (rest1 (if (null? rest0) '() (cdr rest0))))
    (%s-check 'string-kmp-partial-search pat)
    (%s-check 'string-kmp-partial-search s)
    (let-string-start+end (s-start s-end) 'string-kmp-partial-search s rest1
      (let ((plen (vector-length rv)))
        (let loop ((si s-start) (pi i))
          (cond
            ((= pi plen) (- si))
            ((= si s-end) pi)
            (else
             (loop (+ si 1)
                   (kmp-step pat rv (string-ref s si) pi c= p-start)))))))))

(define (%str-contains who s1 s2 args c=)
  (call-with-values
    (lambda () (%parse-two-str-bounds who s1 s2 args))
    (lambda (start1 end1 start2 end2)
      (let ((plen (- end2 start2)))
        (cond
          ((= plen 0) start1)
          ((> plen (- end1 start1)) #f)
          (else
           (let ((rv (make-kmp-restart-vector s2 c= start2 end2)))
             (let loop ((si start1) (pi 0))
               (let ((npi (kmp-step s2 rv (string-ref s1 si) pi c= start2)))
                 (cond
                   ((= npi plen) (+ (- si plen) 1))
                   ((= (+ si 1) end1) #f)
                   (else (loop (+ si 1) npi))))))))))))

(define (string-contains s1 s2 . args)
  (%str-contains 'string-contains s1 s2 args char=?))

(define (string-contains-ci s1 s2 . args)
  (%str-contains 'string-contains-ci s1 s2 args %char-ci=?))

;;; ---- Case Mapping ----

(define (%char-cased? c)
  (or (char-upper-case? c)
      (char-lower-case? c)
      (char-set-contains? char-set:title-case c)
      (char-alphabetic? c)))

(define (string-upcase s . args)
  (let-string-start+end (start end) 'string-upcase s args
    (let* ((len (- end start))
           (res (make-string len #\space)))
      (let loop ((i 0))
        (if (= i len)
            res
            (begin
              (string-set! res i (char-upcase (string-ref s (+ start i))))
              (loop (+ i 1))))))))

(define (string-upcase! s . args)
  (let-string-start+end (start end) 'string-upcase! s args
    (let loop ((i start))
      (if (= i end)
          s
          (begin
            (string-set! s i (char-upcase (string-ref s i)))
            (loop (+ i 1)))))))

(define (string-downcase s . args)
  (let-string-start+end (start end) 'string-downcase s args
    (let* ((len (- end start))
           (res (make-string len #\space)))
      (let loop ((i 0))
        (if (= i len)
            res
            (begin
              (string-set! res i (char-downcase (string-ref s (+ start i))))
              (loop (+ i 1))))))))

(define (string-downcase! s . args)
  (let-string-start+end (start end) 'string-downcase! s args
    (let loop ((i start))
      (if (= i end)
          s
          (begin
            (string-set! s i (char-downcase (string-ref s i)))
            (loop (+ i 1)))))))

(define (string-titlecase! s . args)
  (let-string-start+end (start end) 'string-titlecase! s args
    (let loop ((i start) (prev-cased? #f))
      (if (= i end)
          s
          (let ((c (string-ref s i)))
            (if (%char-cased? c)
                (begin
                  (string-set! s i (if prev-cased? (char-downcase c) (%char-titlecase c)))
                  (loop (+ i 1) #t))
                (loop (+ i 1) #f)))))))

(define (string-titlecase s . args)
  (let-string-start+end (start end) 'string-titlecase s args
    (let ((res (substring s start end)))
      (string-titlecase! res))))

;;; ---- Reverse & Append ----

(define (string-reverse s . args)
  (let-string-start+end (start end) 'string-reverse s args
    (let* ((len (- end start))
           (res (make-string len #\space)))
      (let loop ((i 0))
        (if (= i len)
            res
            (begin
              (string-set! res i (string-ref s (- end 1 i)))
              (loop (+ i 1))))))))

(define (string-reverse! s . args)
  (let-string-start+end (start end) 'string-reverse! s args
    (let loop ((i start) (j (- end 1)))
      (if (>= i j)
          s
          (let ((tmp (string-ref s i)))
            (string-set! s i (string-ref s j))
            (string-set! s j tmp)
            (loop (+ i 1) (- j 1)))))))

(define (string-concatenate string-list)
  (let* ((total (let loop ((xs string-list) (acc 0))
                  (if (null? xs)
                      acc
                      (loop (cdr xs) (+ acc (string-length (%s-check 'string-concatenate (car xs))))))))
         (res (make-string total #\space)))
    (let loop ((xs string-list) (pos 0))
      (if (null? xs)
          res
          (let* ((s (car xs))
                 (len (string-length s)))
            (string-copy! res pos s)
            (loop (cdr xs) (+ pos len)))))))

(define (string-concatenate/shared string-list)
  (cond
    ((null? string-list) "")
    ((null? (cdr string-list)) (%s-check 'string-concatenate/shared (car string-list)))
    (else (string-concatenate string-list))))

(define (string-append/shared . strs)
  (string-concatenate/shared strs))

(define (string-concatenate-reverse string-list . args)
  (let ((rev (reverse string-list)))
    (if (null? args)
        (string-concatenate rev)
        (let* ((final-s (%s-check 'string-concatenate-reverse (car args)))
               (rest (cdr args))
               (end (if (null? rest)
                        (string-length final-s)
                        (if (null? (cdr rest))
                            (car rest)
                            (%srfi-error "too many arguments" 'string-concatenate-reverse rest)))))
          (%idx-check 'string-concatenate-reverse final-s 0 end)
          (string-concatenate (append rev (list (substring final-s 0 end))))))))

(define (string-concatenate-reverse/shared string-list . args)
  (apply string-concatenate-reverse string-list args))

;;; ---- Fold, Unfold & Map ----

(define (string-map proc s . args)
  (%s-check 'string-map s)
  (if (and (pair? args) (string? (car args)))
      (apply %r5rs-string-map proc s args)
      (let-string-start+end (start end) 'string-map s args
        (let* ((len (- end start))
               (res (make-string len #\space)))
          (let loop ((i 0))
            (if (= i len)
                res
                (begin
                  (string-set! res i (proc (string-ref s (+ start i))))
                  (loop (+ i 1)))))))))

(define (string-map! proc s . args)
  (let-string-start+end (start end) 'string-map! s args
    (let loop ((i start))
      (when (< i end)
        (string-set! s i (proc (string-ref s i)))
        (loop (+ i 1))))
    s))

(define (string-fold kons knil s . args)
  (let-string-start+end (start end) 'string-fold s args
    (let loop ((i start) (acc knil))
      (if (= i end)
          acc
          (loop (+ i 1) (kons (string-ref s i) acc))))))

(define (string-fold-right kons knil s . args)
  (let-string-start+end (start end) 'string-fold-right s args
    (let loop ((i (- end 1)) (acc knil))
      (if (< i start)
          acc
          (loop (- i 1) (kons (string-ref s i) acc))))))

(define string-unfold
  (case-lambda
    ((p f g seed) (string-unfold p f g seed "" (lambda (_) "")))
    ((p f g seed base) (string-unfold p f g seed base (lambda (_) "")))
    ((p f g seed base make-final)
     (%s-check 'string-unfold base)
     (let loop ((sd seed) (acc '()))
       (if (p sd)
           (let ((tail (%s-check 'string-unfold (make-final sd))))
             (string-append base (list->string (reverse acc)) tail))
           (loop (g sd) (cons (f sd) acc)))))))

(define string-unfold-right
  (case-lambda
    ((p f g seed) (string-unfold-right p f g seed "" (lambda (_) "")))
    ((p f g seed base) (string-unfold-right p f g seed base (lambda (_) "")))
    ((p f g seed base make-final)
     (%s-check 'string-unfold-right base)
     (let loop ((sd seed) (acc '()))
       (if (p sd)
           (let ((head (%s-check 'string-unfold-right (make-final sd))))
             (string-append head (list->string acc) base))
           (loop (g sd) (cons (f sd) acc)))))))

(define (string-for-each proc s . args)
  (%s-check 'string-for-each s)
  (if (and (pair? args) (string? (car args)))
      (apply %r5rs-string-for-each proc s args)
      (let-string-start+end (start end) 'string-for-each s args
        (let loop ((i start))
          (when (< i end)
            (proc (string-ref s i))
            (loop (+ i 1)))))))

(define (string-for-each-index proc s . args)
  (let-string-start+end (start end) 'string-for-each-index s args
    (let loop ((i start))
      (when (< i end)
        (proc i)
        (loop (+ i 1))))))

;;; ---- Replicate & Rotate ----

(define (xsubstring s from . args)
  (%s-check 'xsubstring s)
  (unless (and (integer? from) (exact? from))
    (%srfi-error "expected exact integer from" 'xsubstring from))
  (let* ((to (if (or (null? args) (not (car args))) #f (car args)))
         (s-args (if (null? args) '() (cdr args))))
    (let-string-start+end (start end) 'xsubstring s s-args
      (let* ((slen (- end start))
             (actual-to (or to (+ from slen))))
        (unless (and (integer? actual-to) (exact? actual-to))
          (%srfi-error "expected exact integer to" 'xsubstring actual-to))
        (let ((rlen (- actual-to from)))
          (cond
            ((< rlen 0) (%srfi-error "to < from in xsubstring" 'xsubstring from actual-to))
            ((= rlen 0) "")
            ((= slen 0) (%srfi-error "cannot replicate empty substring" 'xsubstring))
            (else
             (let ((res (make-string rlen #\space)))
               (let loop ((i 0))
                 (if (= i rlen)
                     res
                     (begin
                       (string-set! res i (string-ref s (+ start (modulo (+ from i) slen))))
                       (loop (+ i 1)))))))))))))

(define (string-xcopy! target tstart s sfrom . args)
  (%s-check 'string-xcopy! target)
  (%s-check 'string-xcopy! s)
  (let ((sub (apply xsubstring s sfrom args)))
    (string-copy! target tstart sub)))

;;; ---- Misc, Filter, Delete ----

(define (string-replace s1 s2 start1 end1 . args)
  (%s-check 'string-replace s1)
  (%idx-check 'string-replace s1 start1 end1)
  (let-string-start+end (start2 end2) 'string-replace s2 args
    (string-append (substring s1 0 start1)
                   (substring s2 start2 end2)
                   (substring s1 end1 (string-length s1)))))

(define (string-tokenize s . args)
  (%s-check 'string-tokenize s)
  (let* ((token-set (if (null? args) char-set:graphic (car args)))
         (s-args (if (null? args) '() (cdr args)))
         (pred (%->char-pred 'string-tokenize token-set)))
    (let-string-start+end (start end) 'string-tokenize s s-args
      (let loop ((i end) (acc '()))
        (let skip ((j (- i 1)))
          (if (< j start)
              acc
              (if (pred (string-ref s j))
                  (let scan ((k (- j 1)))
                    (if (or (< k start) (not (pred (string-ref s k))))
                        (loop (+ k 1) (cons (substring s (+ k 1) (+ j 1)) acc))
                        (scan (- k 1))))
                  (skip (- j 1)))))))))

(define (string-filter criterion s . args)
  (let ((pred (%->char-pred 'string-filter criterion)))
    (let-string-start+end (start end) 'string-filter s args
      (let loop ((i (- end 1)) (acc '()))
        (if (< i start)
            (list->string acc)
            (let ((c (string-ref s i)))
              (loop (- i 1) (if (pred c) (cons c acc) acc))))))))

(define (string-delete criterion s . args)
  (let ((pred (%->char-pred 'string-delete criterion)))
    (let-string-start+end (start end) 'string-delete s args
      (let loop ((i (- end 1)) (acc '()))
        (if (< i start)
            (list->string acc)
            (let ((c (string-ref s i)))
              (loop (- i 1) (if (pred c) acc (cons c acc)))))))))

  (define (string->list s . args)
    (let-string-start+end (start end) 'string->list s args
      (let loop ((i (- end 1)) (acc '()))
        (if (< i start)
            acc
            (loop (- i 1) (cons (string-ref s i) acc))))))

  (define (string-copy s . args)
    (let-string-start+end (start end) 'string-copy s args
      (substring s start end)))

  (define (string-copy! target tstart s . args)
    (%s-check 'string-copy! target)
    (let-string-start+end (start end) 'string-copy! s args
      (let ((count (- end start))
            (tlen (string-length target)))
        (unless (and (integer? tstart) (exact? tstart) (<= 0 tstart) (<= (+ tstart count) tlen))
          (%srfi-error "target range out of bounds" 'string-copy! target tstart count))
        (if (and (eq? target s) (> tstart start))
            (let loop ((i (- count 1)))
              (when (>= i 0)
                (string-set! target (+ tstart i) (string-ref s (+ start i)))
                (loop (- i 1))))
            (let loop ((i 0))
              (when (< i count)
                (string-set! target (+ tstart i) (string-ref s (+ start i)))
                (loop (+ i 1))))))))

  (define (string-fill! s ch . args)
    (%s-check 'string-fill! s)
    (unless (char? ch) (%srfi-error "expected char" 'string-fill! ch))
    (let-string-start+end (start end) 'string-fill! s args
      (let loop ((i start))
        (when (< i end)
          (string-set! s i ch)
          (loop (+ i 1))))))
)

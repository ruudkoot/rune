;;; Numeric procedures for R7RS (scheme base):
;;; exact-integer?, square, rounding, floor/, truncate/, exact-integer-sqrt,
;;; rationalize, expt, number->string, string->number.

(define (exact-integer? x)
  (and (integer? x) (exact? x)))

(define (square z)
  (if (number? z)
      (* z z)
      (error "square: expected number" z)))

(define (%real-nan? x)
  (and (real? x) (inexact? x) (not (= x x))))

(define (%real-inf? x)
  (and (real? x) (inexact? x) (= x x) (not (= x 0.0)) (= x (* 2.0 x))))

(define (%real-nonfinite? x)
  (and (real? x) (inexact? x)
       (or (not (= x x))
           (and (not (= x 0.0)) (= x (* 2.0 x))))))

(define (floor x)
  (if (not (real? x))
      (error "floor: expected real number" x)
      (cond
        ((integer? x) x)
        ((%real-nonfinite? x) x)
        (else
         (let* ((ex (if (exact? x) x (exact x)))
                (n (numerator ex))
                (d (denominator ex))
                (q (quotient n d))
                (r (remainder n d))
                (res (if (and (< n 0) (not (= r 0))) (- q 1) q)))
           (if (exact? x) res (inexact res)))))))

(define (ceiling x)
  (if (not (real? x))
      (error "ceiling: expected real number" x)
      (cond
        ((integer? x) x)
        ((%real-nonfinite? x) x)
        (else
         (let* ((ex (if (exact? x) x (exact x)))
                (n (numerator ex))
                (d (denominator ex))
                (q (quotient n d))
                (r (remainder n d))
                (res (if (and (> n 0) (not (= r 0))) (+ q 1) q)))
           (if (exact? x)
               res
               (if (and (= res 0) (< x 0.0)) -0.0 (inexact res))))))))

(define (truncate x)
  (if (not (real? x))
      (error "truncate: expected real number" x)
      (cond
        ((integer? x) x)
        ((%real-nonfinite? x) x)
        (else
         (let* ((ex (if (exact? x) x (exact x)))
                (res (quotient (numerator ex) (denominator ex))))
           (if (exact? x)
               res
               (if (and (= res 0) (< x 0.0)) -0.0 (inexact res))))))))

(define (round x)
  (if (not (real? x))
      (error "round: expected real number" x)
      (cond
        ((integer? x) x)
        ((%real-nonfinite? x) x)
        (else
         (let* ((ex (if (exact? x) x (exact x)))
                (n (numerator ex))
                (d (denominator ex))
                (q (quotient n d))
                (r (remainder n d))
                (twice-r (* 2 (abs r)))
                (res (cond
                       ((< twice-r d) q)
                       ((> twice-r d) (if (< n 0) (- q 1) (+ q 1)))
                       ((even? q) q)
                       (else (if (< n 0) (- q 1) (+ q 1))))))
           (if (exact? x)
               res
               (if (and (= res 0) (< x 0.0)) -0.0 (inexact res))))))))

(define (floor/ n1 n2)
  (if (not (and (real? n1) (real? n2)))
      (error "floor/: expected real numbers" n1 n2)
      (let* ((q (floor (/ n1 n2)))
             (r (- n1 (* q n2))))
        (values q r))))

(define (floor-quotient n1 n2)
  (if (not (and (real? n1) (real? n2)))
      (error "floor-quotient: expected real numbers" n1 n2)
      (floor (/ n1 n2))))

(define (floor-remainder n1 n2)
  (call-with-values
   (lambda () (floor/ n1 n2))
   (lambda (q r) r)))

(define (truncate/ n1 n2)
  (if (not (and (real? n1) (real? n2)))
      (error "truncate/: expected real numbers" n1 n2)
      (let* ((q (truncate (/ n1 n2)))
             (r (- n1 (* q n2))))
        (values q r))))

(define (truncate-quotient n1 n2)
  (if (not (and (real? n1) (real? n2)))
      (error "truncate-quotient: expected real numbers" n1 n2)
      (truncate (/ n1 n2))))

(define (truncate-remainder n1 n2)
  (call-with-values
   (lambda () (truncate/ n1 n2))
   (lambda (q r) r)))

(define (exact-integer-sqrt k)
  (if (not (and (exact-integer? k) (>= k 0)))
      (error "exact-integer-sqrt: expected exact non-negative integer" k)
      (cond
        ((= k 0) (values 0 0))
        ((< k 4) (values 1 (- k 1)))
        (else
         (let* ((guess
                 (let scale ((hi k) (pow 1))
                   (if (<= hi 0)
                       pow
                       (scale (quotient hi 4) (* pow 2)))))
                (s
                 (let loop ((x guess))
                   (let ((next (quotient (+ x (quotient k x)) 2)))
                     (if (>= next x) x (loop next))))))
           (values s (- k (* s s))))))))

(define rationalize
  (letrec ((simplest-pos
            (lambda (lo hi)
              (if (integer? lo)
                  lo
                  (let ((flo (floor lo))
                        (fhi (floor hi)))
                    (if (< flo fhi)
                        (+ flo 1)
                        (+ flo (/ 1 (simplest-pos (/ 1 (- hi flo))
                                                  (/ 1 (- lo flo)))))))))))
    (lambda (x y)
      (if (not (and (real? x) (real? y)))
          (error "rationalize: expected real numbers" x y)
          (if (or (%real-nonfinite? x) (%real-nonfinite? y))
              (if (or (not (= x x)) (not (= y y)))
                  (/ 0.0 0.0)
                  (if (%real-nonfinite? y)
                      (if (%real-nonfinite? x) (/ 0.0 0.0) 0.0)
                      x))
              (let ((exact-out? (and (exact? x) (exact? y)))
                    (rx (exact x))
                    (ry (abs (exact y))))
                (let ((lo (- rx ry))
                      (hi (+ rx ry)))
                  (let ((res (cond
                               ((and (<= lo 0) (<= 0 hi)) 0)
                               ((< hi 0) (- (simplest-pos (- hi) (- lo))))
                               (else (simplest-pos lo hi)))))
                    (if exact-out? res (inexact res))))))))))

(define (%base-exp-real x0)
  (let ((ln2 0.6931471805599453)
        (ln2-hi 0.6931471803691238)
        (ln2-lo 1.9082149292705877e-10)
        (x (real-part (inexact x0))))
    (cond
      ((not (= x x)) x)
      ((> x 709.782712893384) (/ 1.0 0.0))
      ((< x -745.1332191019412) 0.0)
      (else
       (let* ((k (round (exact (real-part (/ x ln2)))))
              (kf (inexact k))
              (r (- (- x (real-part (* kf ln2-hi))) (real-part (* kf ln2-lo)))))
         (let series ((i 1) (term 1.0) (sum 1.0))
           (if (> i 22)
               (let scale ((v sum) (m k))
                 (cond
                   ((> m 0) (scale (real-part (* v 2.0)) (- m 1)))
                   ((< m 0) (scale (real-part (* v 0.5)) (+ m 1)))
                   (else v)))
               (let ((next-term (real-part (* term (real-part (/ r (inexact i)))))))
                 (series (+ i 1) next-term (+ sum next-term))))))))))

(define (%base-log-pos-real x0)
  (let ((ln2-hi 0.6931471803691238)
        (ln2-lo 1.9082149292705877e-10)
        (sqrt2 1.4142135623730951)
        (sqrt0.5 0.7071067811865476)
        (x (real-part (inexact x0))))
    (if (%real-nonfinite? x)
        (if (and (= x x) (< x 0.0)) (/ 0.0 0.0) x)
        (let scale ((v x) (k 0))
          (cond
            ((< v sqrt0.5) (scale (real-part (* v 2.0)) (- k 1)))
            ((>= v sqrt2) (scale (real-part (* v 0.5)) (+ k 1)))
            (else
             (let* ((u (real-part (/ (- v 1.0) (+ v 1.0))))
                    (u2 (real-part (* u u))))
               (let series ((i 1) (pow u) (sum 0.0))
                 (if (> i 25)
                     (let ((kf (inexact k)))
                       (+ (real-part (* 2.0 sum))
                          (real-part (* kf ln2-lo))
                          (real-part (* kf ln2-hi))))
                     (series (+ i 2)
                             (real-part (* pow u2))
                             (+ sum (real-part (/ pow (inexact i))))))))))))))

(define (%base-cos-real x0)
  (let ((pi/2 1.5707963267948966)
        (pio2-1 1.5707963267341256)
        (pio2-2 6.077100506506192e-11)
        (pio2-3 -1.9469503569952735e-21)
        (x (real-part (inexact x0))))
    (if (%real-nonfinite? x)
        (/ 0.0 0.0)
        (let* ((k (round (exact (real-part (/ x pi/2)))))
               (kf (inexact k))
               (r (- (- (- x (real-part (* kf pio2-1))) (real-part (* kf pio2-2))) (real-part (* kf pio2-3))))
               (q (modulo k 4))
               (sin-core (lambda (t)
                           (let ((t2 (- (real-part (* t t)))))
                             (let loop ((i 3) (term t) (sum t))
                               (if (> i 21)
                                   sum
                                   (let ((nxt (real-part (/ (real-part (* term t2)) (inexact (* (- i 1) i))))))
                                     (loop (+ i 2) nxt (+ sum nxt))))))))
               (cos-core (lambda (t)
                           (let ((t2 (- (real-part (* t t)))))
                             (let loop ((i 2) (term 1.0) (sum 1.0))
                               (if (> i 20)
                                   sum
                                   (let ((nxt (real-part (/ (real-part (* term t2)) (inexact (* (- i 1) i))))))
                                     (loop (+ i 2) nxt (+ sum nxt)))))))))
          (cond
            ((= q 0) (cos-core r))
            ((= q 1) (- (sin-core r)))
            ((= q 2) (- (cos-core r)))
            (else (sin-core r)))))))

(define (%base-sin-real x0)
  (let ((pi/2 1.5707963267948966))
    (%base-cos-real (- pi/2 (real-part (inexact x0))))))

(define (%base-exp z)
  (if (and (exact? z) (= z 0))
      1
      (if (real? z)
          (%base-exp-real z)
          (let ((ea (%base-exp-real (real-part z)))
                (b (real-part (inexact (imag-part z)))))
            (make-rectangular (real-part (* ea (%base-cos-real b)))
                              (real-part (* ea (%base-sin-real b))))))))

(define (%base-log z)
  (cond
    ((and (exact? z) (= z 1)) 0)
    ((and (real? z) (> z 0)) (%base-log-pos-real z))
    ((= z 0) (/ -1.0 0.0))
    (else
     (make-rectangular (%base-log-pos-real (magnitude z)) (core:angle z)))))

(define expt
  (let ((ipow (lambda (b n)
                (let loop ((base b) (e n) (acc 1))
                  (cond
                    ((= e 0) acc)
                    ((even? e) (loop (* base base) (quotient e 2) acc))
                    (else (loop base (- e 1) (* acc base))))))))
    (lambda (z1 z2)
      (if (not (and (number? z1) (number? z2)))
          (error "expt: expected numbers" z1 z2)
          (cond
            ((= z2 0)
             (if (and (exact? z2) (or (exact? z1) (and (real? z1) (%real-nan? z1))))
                 1
                 1.0))
            ((= z1 1)
             (if (and (exact? z1) (exact? z2)) 1 1.0))
            ((and (real? z1) (%real-nan? z1)) z1)
            ((and (real? z2) (%real-nan? z2)) z2)
            ((integer? z2)
             (let* ((ez2 (if (exact? z2) z2 (exact z2)))
                    (res (if (>= ez2 0)
                             (ipow z1 ez2)
                             (if (= z1 0)
                                 (if (and (exact? z1) (exact? z2))
                                     (error "expt: division by zero" z1 z2)
                                     (/ 1.0 0.0))
                                 (/ 1 (ipow z1 (- ez2))))))
                    (res2 (if (and (exact? z1) (exact? z2)) res (inexact res))))
               (if (real? z1) (real-part res2) res2)))
            ((= z1 0)
             (if (> (real-part z2) 0)
                 (if (and (exact? z1) (exact? z2)) 0 0.0)
                 (if (and (exact? z1) (exact? z2))
                     (error "expt: zero raised to non-positive power" z1 z2)
                     (/ 1.0 0.0))))
            ((and (real? z1) (>= z1 0) (real? z2))
             (%base-exp-real (real-part (* z2 (%base-log z1)))))
            (else
             (%base-exp (* z2 (%base-log z1)))))))))

;;; ---- number->string ----

(define (%int->str-radix n radix)
  (let ((digits "0123456789abcdef"))
    (if (= n 0)
        "0"
        (let ((neg (< n 0)))
          (let loop ((v (abs n)) (acc '()))
            (if (= v 0)
                (list->string (if neg (cons #\- acc) acc))
                (loop (quotient v radix)
                      (cons (string-ref digits (remainder v radix)) acc))))))))

(define (%real->str-radix x radix)
  (cond
    ((exact? x)
     (if (integer? x)
         (%int->str-radix x radix)
         (string-append (%int->str-radix (numerator x) radix)
                        "/"
                        (%int->str-radix (denominator x) radix))))
    ((not (= radix 10))
     (error "number->string: inexact number requires radix 10" x radix))
    ((%real-nan? x) "+nan.0")
    ((and (inexact? x) (= x (/ 1.0 0.0))) "+inf.0")
    ((and (inexact? x) (= x (/ -1.0 0.0))) "-inf.0")
    (else (core:number->string x))))

(define (number->string z . rest)
  (if (not (number? z))
      (error "number->string: expected number" z)
      (let ((radix (cond
                     ((null? rest) 10)
                     ((null? (cdr rest)) (car rest))
                     (else (error "number->string: expected 1 or 2 arguments" (cons z rest))))))
        (if (not (or (eqv? radix 2) (eqv? radix 8) (eqv? radix 10) (eqv? radix 16)))
            (error "number->string: invalid radix" radix)
            (if (real? z)
                (%real->str-radix z radix)
                (let* ((re (real-part z))
                       (im (imag-part z))
                       (re-s (%real->str-radix re radix))
                       (im-s (%real->str-radix im radix))
                       (has-sign (and (> (string-length im-s) 0)
                                      (let ((c0 (string-ref im-s 0)))
                                        (or (char=? c0 #\+) (char=? c0 #\-))))))
                  (string-append
                   re-s
                   (if has-sign "" "+")
                   (if (and (= (abs im) 1) (not (inexact? im)))
                       (if (< im 0) "-" "")
                       (if (string=? im-s "-1.0") "-1.0" im-s))
                   "i")))))))

;;; ---- string->number ----

(define (%char-downcase-ascii ch)
  (let ((cp (char->integer ch)))
    (if (and (>= cp 65) (<= cp 90))
        (integer->char (+ cp 32))
        ch)))

(define (%digit-val ch radix)
  (let* ((c (%char-downcase-ascii ch))
         (cp (char->integer c))
         (v (cond
              ((and (>= cp 48) (<= cp 57)) (- cp 48))
              ((and (>= cp 97) (<= cp 102)) (- cp 87))
              (else -1))))
    (if (and (>= v 0) (< v radix)) v #f)))

(define (%string-ci-prefix=? s pos pat)
  (let ((n (string-length s))
        (m (string-length pat)))
    (and (<= (+ pos m) n)
         (let loop ((i 0))
           (if (= i m)
               #t
               (and (char=? (%char-downcase-ascii (string-ref s (+ pos i)))
                            (%char-downcase-ascii (string-ref pat i)))
                    (loop (+ i 1))))))))

(define (%parse-uinteger s pos end radix)
  (if (>= pos end)
      #f
      (let loop ((i pos) (acc 0) (cnt 0))
        (if (>= i end)
            (if (> cnt 0) (cons acc i) #f)
            (let ((d (%digit-val (string-ref s i) radix)))
              (if d
                  (loop (+ i 1) (+ (* acc radix) d) (+ cnt 1))
                  (if (> cnt 0) (cons acc i) #f)))))))

(define (%parse-decimal-exp s pos end)
  (if (>= pos end)
      (cons 0 pos)
      (let ((c (%char-downcase-ascii (string-ref s pos))))
        (if (or (char=? c #\e) (char=? c #\s) (char=? c #\f) (char=? c #\d) (char=? c #\l))
            (let ((i0 (+ pos 1)))
              (if (>= i0 end)
                  #f
                  (let* ((sc (string-ref s i0))
                         (neg (char=? sc #\-))
                         (i1 (if (or (char=? sc #\+) (char=? sc #\-)) (+ i0 1) i0))
                         (p (%parse-uinteger s i1 end 10)))
                    (if p
                        (cons (if neg (- (car p)) (car p)) (cdr p))
                        #f))))
            (cons 0 pos)))))

(define (%pow10 n)
  (let loop ((base 10) (e n) (acc 1))
    (cond
      ((= e 0) acc)
      ((even? e) (loop (* base base) (quotient e 2) acc))
      (else (loop base (- e 1) (* acc base))))))

(define (%make-decimal-val int-val frac-val frac-len exp-val exactness)
  (let* ((scaled-num (+ (* int-val (%pow10 frac-len)) frac-val))
         (net-exp (- exp-val frac-len))
         (exact-val (if (>= net-exp 0)
                        (* scaled-num (%pow10 net-exp))
                        (/ scaled-num (%pow10 (- net-exp))))))
    (if (eq? exactness 'exact)
        exact-val
        (if (or (> net-exp 310) (< net-exp -330))
            (if (> net-exp 310)
                (if (= scaled-num 0) 0.0 (/ 1.0 0.0))
                0.0)
            (inexact exact-val)))))

(define (%parse-ureal s pos end radix exactness)
  (if (>= pos end)
      #f
      (let ((ch (string-ref s pos)))
        (if (and (= radix 10) (char=? ch #\.))
            (let ((fp (%parse-uinteger s (+ pos 1) end 10)))
              (if fp
                  (let* ((frac-val (car fp))
                         (frac-end (cdr fp))
                         (frac-len (- frac-end (+ pos 1)))
                         (ep (%parse-decimal-exp s frac-end end)))
                    (if ep
                        (cons (%make-decimal-val 0 frac-val frac-len (car ep) exactness)
                              (cdr ep))
                        #f))
                  #f))
            (let ((ip (%parse-uinteger s pos end radix)))
              (if (not ip)
                  #f
                  (let ((ival (car ip))
                        (i1 (cdr ip)))
                    (cond
                      ((and (< i1 end) (char=? (string-ref s i1) #\/))
                       (let ((dp (%parse-uinteger s (+ i1 1) end radix)))
                         (if (and dp (> (car dp) 0))
                             (let ((q (/ ival (car dp))))
                               (cons (if (eq? exactness 'inexact) (inexact q) q)
                                     (cdr dp)))
                             #f)))
                      ((and (= radix 10) (< i1 end) (char=? (string-ref s i1) #\.))
                       (let* ((i2 (+ i1 1))
                              (fp (%parse-uinteger s i2 end 10))
                              (frac-val (if fp (car fp) 0))
                              (frac-end (if fp (cdr fp) i2))
                              (frac-len (- frac-end i2))
                              (ep (%parse-decimal-exp s frac-end end)))
                         (if ep
                             (cons (%make-decimal-val ival frac-val frac-len (car ep) exactness)
                                   (cdr ep))
                             #f)))
                      ((and (= radix 10) (< i1 end)
                            (let ((c (%char-downcase-ascii (string-ref s i1))))
                              (or (char=? c #\e) (char=? c #\s) (char=? c #\f) (char=? c #\d) (char=? c #\l))))
                       (let ((ep (%parse-decimal-exp s i1 end)))
                         (if ep
                             (cons (%make-decimal-val ival 0 0 (car ep) exactness)
                                   (cdr ep))
                             #f)))
                      (else
                       (cons (if (eq? exactness 'inexact) (inexact ival) ival) i1))))))))))

(define (%parse-infnan s pos end exactness)
  (cond
    ((%string-ci-prefix=? s pos "+inf.0")
     (if (eq? exactness 'exact) #f (cons (/ 1.0 0.0) (+ pos 6))))
    ((%string-ci-prefix=? s pos "-inf.0")
     (if (eq? exactness 'exact) #f (cons (/ -1.0 0.0) (+ pos 6))))
    ((%string-ci-prefix=? s pos "+nan.0")
     (if (eq? exactness 'exact) #f (cons (/ 0.0 0.0) (+ pos 6))))
    ((%string-ci-prefix=? s pos "-nan.0")
     (if (eq? exactness 'exact) #f (cons (/ 0.0 0.0) (+ pos 6))))
    (else #f)))

(define (%parse-real s pos end radix exactness)
  (let ((in (%parse-infnan s pos end exactness)))
    (if in
        in
        (if (>= pos end)
            #f
            (let* ((c (string-ref s pos))
                   (neg (char=? c #\-))
                   (i0 (if (or (char=? c #\+) (char=? c #\-)) (+ pos 1) pos))
                   (up (%parse-ureal s i0 end radix exactness)))
              (if up
                  (let ((v (car up)))
                    (cons (if neg
                              (if (and (inexact? v) (= v 0.0)) -0.0 (- v))
                              v)
                          (cdr up)))
                  #f))))))

(define (string->number str . rest)
  (if (not (string? str))
      (error "string->number: expected string" str)
      (let ((default-radix
              (cond
                ((null? rest) 10)
                ((null? (cdr rest))
                 (let ((r (car rest)))
                   (if (or (eqv? r 2) (eqv? r 8) (eqv? r 10) (eqv? r 16))
                       r
                       (error "string->number: invalid radix" r))))
                (else (error "string->number: expected 1 or 2 arguments" (cons str rest))))))
        (let* ((len (string-length str))
               (p0 (let loop ((i 0) (rad #f) (ex #f))
                     (if (< (+ i 1) len)
                         (if (char=? (string-ref str i) #\#)
                             (let ((c (%char-downcase-ascii (string-ref str (+ i 1)))))
                               (cond
                                 ((and (not rad) (char=? c #\b)) (loop (+ i 2) 2 ex))
                                 ((and (not rad) (char=? c #\o)) (loop (+ i 2) 8 ex))
                                 ((and (not rad) (char=? c #\d)) (loop (+ i 2) 10 ex))
                                 ((and (not rad) (char=? c #\x)) (loop (+ i 2) 16 ex))
                                 ((and (not ex) (char=? c #\e)) (loop (+ i 2) rad 'exact))
                                 ((and (not ex) (char=? c #\i)) (loop (+ i 2) rad 'inexact))
                                 (else #f)))
                             (list i (or rad default-radix) ex))
                         (list i (or rad default-radix) ex)))))
          (if (not p0)
              #f
              (let ((pos (car p0))
                    (radix (cadr p0))
                    (exactness (cadr (cdr p0))))
                (if (>= pos len)
                    #f
                    (let* ((finish-complex
                            (lambda (re im)
                              (let ((z (make-rectangular re im)))
                                (cond
                                  ((eq? exactness 'exact)
                                   (if (and (%real-nonfinite? (real-part z)) #f)
                                       #f
                                       (if (or (%real-nonfinite? re) (%real-nonfinite? im))
                                           #f
                                           (exact z))))
                                  ((eq? exactness 'inexact) (inexact z))
                                  (else z)))))
                           (parse-imag-tail
                            (lambda (re sign-pos)
                              (let ((sc (string-ref str sign-pos)))
                                (if (or (char=? sc #\+) (char=? sc #\-))
                                    (let ((inf (%parse-infnan str sign-pos len exactness)))
                                      (if inf
                                          (let ((j (cdr inf)))
                                            (if (and (= (+ j 1) len)
                                                     (char=? (%char-downcase-ascii (string-ref str j)) #\i))
                                                (finish-complex re (car inf))
                                                #f))
                                          (if (and (= (+ sign-pos 2) len)
                                                   (char=? (%char-downcase-ascii (string-ref str (+ sign-pos 1))) #\i))
                                              (let ((im (if (char=? sc #\-) -1 1)))
                                                (finish-complex re (if (eq? exactness 'inexact) (inexact im) im)))
                                              (let ((up (%parse-ureal str (+ sign-pos 1) len radix exactness)))
                                                (if (and up
                                                         (= (+ (cdr up) 1) len)
                                                         (char=? (%char-downcase-ascii (string-ref str (cdr up))) #\i))
                                                    (finish-complex re (if (char=? sc #\-) (- (car up)) (car up)))
                                                    #f)))))
                                    #f)))))
                      (let ((c0 (string-ref str pos)))
                        (if (and (or (char=? c0 #\+) (char=? c0 #\-))
                                 (= (+ pos 2) len)
                                 (char=? (%char-downcase-ascii (string-ref str (+ pos 1))) #\i))
                            (finish-complex (if (eq? exactness 'inexact) 0.0 0)
                                            (if (char=? c0 #\-)
                                                (if (eq? exactness 'inexact) -1.0 -1)
                                                (if (eq? exactness 'inexact) 1.0 1)))
                            (let ((pure-inf-i (and (or (char=? c0 #\+) (char=? c0 #\-))
                                                   (%parse-infnan str pos len exactness))))
                              (if (and pure-inf-i
                                       (= (+ (cdr pure-inf-i) 1) len)
                                       (char=? (%char-downcase-ascii (string-ref str (cdr pure-inf-i))) #\i))
                                  (finish-complex 0 (car pure-inf-i))
                                  (let ((rp (%parse-real str pos len radix exactness)))
                                    (if rp
                                        (let ((re (car rp))
                                              (nxt (cdr rp)))
                                          (cond
                                            ((= nxt len) re)
                                            ((and (< nxt len) (char=? (string-ref str nxt) #\@))
                                             (let ((ap (%parse-real str (+ nxt 1) len radix exactness)))
                                               (if (and ap (= (cdr ap) len))
                                                   (let ((mag re)
                                                         (ang (car ap)))
                                                     (cond
                                                       ((and (exact? ang) (= ang 0) (not (eq? exactness 'inexact))) mag)
                                                       ((eq? exactness 'exact)
                                                        (if (= ang 0) (exact mag) #f))
                                                       (else (core:make-polar mag ang))))
                                                   #f)))
                                            ((and (or (char=? c0 #\+) (char=? c0 #\-))
                                                  (= (+ nxt 1) len)
                                                  (char=? (%char-downcase-ascii (string-ref str nxt)) #\i))
                                             (finish-complex (if (eq? exactness 'inexact) 0.0 0) re))
                                            ((< nxt len)
                                             (parse-imag-tail re nxt))
                                            (else #f)))
                                        (if (or (char=? c0 #\+) (char=? c0 #\-))
                                            (parse-imag-tail (if (eq? exactness 'inexact) 0.0 0) pos)
                                            #f)))))))))))))))

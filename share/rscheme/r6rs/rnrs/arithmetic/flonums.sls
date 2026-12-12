#!r6rs
(library (rnrs arithmetic flonums (6))
  (export
    flonum? real->flonum
    fl=? fl<? fl>? fl<=? fl>=?
    flinteger? flzero? flpositive? flnegative? flodd? fleven?
    flfinite? flinfinite? flnan?
    flmax flmin
    fl+ fl- fl* fl/ flabs
    fldiv flmod fldiv-and-mod
    fldiv0 flmod0 fldiv0-and-mod0
    flnumerator fldenominator
    flfloor flceiling fltruncate flround
    flexp fllog flsin flcos fltan flasin flacos flatan flsqrt flexpt
    fixnum->flonum
    &no-infinities make-no-infinities-violation no-infinities-violation?
    &no-nans make-no-nans-violation no-nans-violation?)
  (import
    (rnrs base (6))
    (rnrs control (6))
    (rnrs conditions (6))
    (rnrs exceptions (6))
    (rnrs arithmetic fixnums (6)))

  (define-condition-type &no-infinities &implementation-restriction
    make-no-infinities-violation no-infinities-violation?)

  (define-condition-type &no-nans &implementation-restriction
    make-no-nans-violation no-nans-violation?)

  (define %pos-inf (/ 1.0 0.0))
  (define %neg-inf (/ -1.0 0.0))
  (define %nan (/ 0.0 0.0))
  (define %neg-zero -0.0)
  (define %pi 3.141592653589793)
  (define %pi/2 1.5707963267948966)

  (define (%neg-zero? x)
    (and (= x 0.0) (< (/ 1.0 x) 0.0)))

  (define (flonum? x)
    (and (real? x) (inexact? x)))

  (define (%ensure-fl who x)
    (if (flonum? x)
        x
        (assertion-violation who "expected flonum" x)))

  (define (%ensure-all-fl who xs)
    (let loop ((cur xs))
      (if (null? cur)
          xs
          (begin
            (%ensure-fl who (car cur))
            (loop (cdr cur))))))

  (define (real->flonum x)
    (if (real? x)
        (inexact x)
        (assertion-violation "real->flonum" "expected real number" x)))

  (define (fixnum->flonum fx)
    (if (fixnum? fx)
        (inexact fx)
        (assertion-violation "fixnum->flonum" "expected fixnum" fx)))

  (define (%make-fl-cmp cmp who)
    (lambda (a b . rest)
      (%ensure-fl who a)
      (%ensure-fl who b)
      (%ensure-all-fl who rest)
      (let loop ((prev a) (cur b) (xs rest))
        (if (cmp prev cur)
            (if (null? xs)
                #t
                (loop cur (car xs) (cdr xs)))
            #f))))

  (define fl=? (%make-fl-cmp = "fl=?"))
  (define fl<? (%make-fl-cmp < "fl<?"))
  (define fl>? (%make-fl-cmp > "fl>?"))
  (define fl<=? (%make-fl-cmp <= "fl<=?"))
  (define fl>=? (%make-fl-cmp >= "fl>=?"))

  (define (flnan? fl)
    (%ensure-fl "flnan?" fl)
    (not (= fl fl)))

  (define (flinfinite? fl)
    (%ensure-fl "flinfinite?" fl)
    (and (= fl fl) (not (= fl 0.0)) (= fl (* 2.0 fl))))

  (define (flfinite? fl)
    (%ensure-fl "flfinite?" fl)
    (and (= fl fl) (not (= fl %pos-inf)) (not (= fl %neg-inf))))

  (define (flinteger? fl)
    (%ensure-fl "flinteger?" fl)
    (and (flfinite? fl) (integer? fl)))

  (define (flzero? fl)
    (%ensure-fl "flzero?" fl)
    (= fl 0.0))

  (define (flpositive? fl)
    (%ensure-fl "flpositive?" fl)
    (and (= fl fl) (> fl 0.0)))

  (define (flnegative? fl)
    (%ensure-fl "flnegative?" fl)
    (and (= fl fl) (< fl 0.0)))

  (define (flodd? fl)
    (%ensure-fl "flodd?" fl)
    (if (flinteger? fl)
        (odd? fl)
        (assertion-violation "flodd?" "expected flonum integer" fl)))

  (define (fleven? fl)
    (%ensure-fl "fleven?" fl)
    (if (flinteger? fl)
        (even? fl)
        (assertion-violation "fleven?" "expected flonum integer" fl)))

  (define (flmax fl1 . rest)
    (%ensure-fl "flmax" fl1)
    (%ensure-all-fl "flmax" rest)
    (if (not (= fl1 fl1))
        %nan
        (let loop ((m fl1) (xs rest))
          (if (null? xs)
              m
              (let ((x (car xs)))
                (cond
                  ((not (= x x)) %nan)
                  ((> x m) (loop x (cdr xs)))
                  ((and (= x 0.0) (= m 0.0) (%neg-zero? m) (not (%neg-zero? x)))
                   (loop x (cdr xs)))
                  (else (loop m (cdr xs)))))))))

  (define (flmin fl1 . rest)
    (%ensure-fl "flmin" fl1)
    (%ensure-all-fl "flmin" rest)
    (if (not (= fl1 fl1))
        %nan
        (let loop ((m fl1) (xs rest))
          (if (null? xs)
              m
              (let ((x (car xs)))
                (cond
                  ((not (= x x)) %nan)
                  ((< x m) (loop x (cdr xs)))
                  ((and (= x 0.0) (= m 0.0) (not (%neg-zero? m)) (%neg-zero? x))
                   (loop x (cdr xs)))
                  (else (loop m (cdr xs)))))))))

  (define (fl+ . xs)
    (%ensure-all-fl "fl+" xs)
    (if (null? xs)
        0.0
        (let loop ((acc (car xs)) (rest (cdr xs)))
          (if (null? rest)
              acc
              (loop (real-part (+ acc (car rest))) (cdr rest))))))

  (define (fl* . xs)
    (%ensure-all-fl "fl*" xs)
    (if (null? xs)
        1.0
        (let loop ((acc (car xs)) (rest (cdr xs)))
          (if (null? rest)
              acc
              (loop (real-part (* acc (car rest))) (cdr rest))))))

  (define (fl- fl1 . rest)
    (%ensure-fl "fl-" fl1)
    (%ensure-all-fl "fl-" rest)
    (if (null? rest)
        (real-part (- fl1))
        (let loop ((acc fl1) (xs rest))
          (if (null? xs)
              acc
              (loop (real-part (- acc (car xs))) (cdr xs))))))

  (define (fl/ fl1 . rest)
    (%ensure-fl "fl/" fl1)
    (%ensure-all-fl "fl/" rest)
    (if (null? rest)
        (real-part (/ 1.0 fl1))
        (let loop ((acc fl1) (xs rest))
          (if (null? xs)
              acc
              (loop (real-part (/ acc (car xs))) (cdr xs))))))

  (define (flabs fl)
    (%ensure-fl "flabs" fl)
    (cond
      ((not (= fl fl)) fl)
      ((= fl 0.0) 0.0)
      ((< fl 0.0) (real-part (- fl)))
      (else fl)))

  (define (flfloor fl)
    (%ensure-fl "flfloor" fl)
    (cond
      ((not (= fl fl)) fl)
      ((not (flfinite? fl)) fl)
      ((= fl 0.0) fl)
      (else (real-part (floor fl)))))

  (define (flceiling fl)
    (%ensure-fl "flceiling" fl)
    (cond
      ((not (= fl fl)) fl)
      ((not (flfinite? fl)) fl)
      ((= fl 0.0) fl)
      (else
       (let ((r (real-part (ceiling fl))))
         (if (and (= r 0.0) (< fl 0.0)) %neg-zero r)))))

  (define (fltruncate fl)
    (%ensure-fl "fltruncate" fl)
    (cond
      ((not (= fl fl)) fl)
      ((not (flfinite? fl)) fl)
      ((= fl 0.0) fl)
      (else
       (let ((r (real-part (truncate fl))))
         (if (and (= r 0.0) (< fl 0.0)) %neg-zero r)))))

  (define (flround fl)
    (%ensure-fl "flround" fl)
    (cond
      ((not (= fl fl)) fl)
      ((not (flfinite? fl)) fl)
      ((= fl 0.0) fl)
      (else
       (let ((r (real-part (round fl))))
         (if (and (= r 0.0) (< fl 0.0)) %neg-zero r)))))

  (define (%fldiv-and-mod-raw x y)
    (cond
      ((or (not (flfinite? x)) (= y 0.0) (not (= y y)))
       (let ((q (flfloor (/ x y))))
         (values q (real-part (- x (* q y))))))
      ((flinfinite? y)
       (cond
         ((= x 0.0) (values (if (%neg-zero? x) (if (> y 0.0) %neg-zero 0.0) (if (> y 0.0) 0.0 %neg-zero)) x))
         ((> y 0.0)
          (if (> x 0.0)
              (values 0.0 x)
              (values -1.0 %pos-inf)))
         (else
          (if (> x 0.0)
              (values 0.0 x)
              (values 1.0 %pos-inf)))))
      ((= x 0.0)
       (if (%neg-zero? x)
           (values (if (> y 0.0) %neg-zero 0.0) 0.0)
           (values (if (> y 0.0) 0.0 %neg-zero) 0.0)))
      (else
       (let* ((qx (exact x))
              (qy (exact y))
              (ratio (/ qx qy))
              (q (if (> qy 0) (floor ratio) (ceiling ratio)))
              (r (- qx (* q qy))))
         (values (inexact q) (inexact r))))))

  (define (fldiv-and-mod fl1 fl2)
    (%ensure-fl "fldiv-and-mod" fl1)
    (%ensure-fl "fldiv-and-mod" fl2)
    (%fldiv-and-mod-raw fl1 fl2))

  (define (fldiv fl1 fl2)
    (%ensure-fl "fldiv" fl1)
    (%ensure-fl "fldiv" fl2)
    (call-with-values
      (lambda () (%fldiv-and-mod-raw fl1 fl2))
      (lambda (q r) q)))

  (define (flmod fl1 fl2)
    (%ensure-fl "flmod" fl1)
    (%ensure-fl "flmod" fl2)
    (call-with-values
      (lambda () (%fldiv-and-mod-raw fl1 fl2))
      (lambda (q r) r)))

  (define (%fldiv0-and-mod0-raw x y)
    (if (and (flfinite? x) (flfinite? y) (not (= y 0.0)))
        (let* ((qx (exact x))
               (qy (exact y))
               (ratio (/ qx qy))
               (q0 (if (> qy 0) (floor ratio) (ceiling ratio)))
               (r0 (- qx (* q0 qy)))
               (half-abs-y (/ (abs qy) 2)))
          (call-with-values
            (lambda ()
              (cond
                ((< r0 half-abs-y) (values q0 r0))
                ((> qy 0) (values (+ q0 1) (- r0 qy)))
                (else (values (- q0 1) (+ r0 qy)))))
            (lambda (q r)
              (let ((fq (if (and (= q 0) (%neg-zero? x))
                            (if (> y 0.0) %neg-zero 0.0)
                            (inexact q)))
                    (fr (if (and (= r 0) (%neg-zero? x)) %neg-zero (inexact r))))
                (values fq fr)))))
        (call-with-values
          (lambda () (%fldiv-and-mod-raw x y))
          (lambda (q r) (values q r)))))

  (define (fldiv0-and-mod0 fl1 fl2)
    (%ensure-fl "fldiv0-and-mod0" fl1)
    (%ensure-fl "fldiv0-and-mod0" fl2)
    (%fldiv0-and-mod0-raw fl1 fl2))

  (define (fldiv0 fl1 fl2)
    (%ensure-fl "fldiv0" fl1)
    (%ensure-fl "fldiv0" fl2)
    (call-with-values
      (lambda () (%fldiv0-and-mod0-raw fl1 fl2))
      (lambda (q r) q)))

  (define (flmod0 fl1 fl2)
    (%ensure-fl "flmod0" fl1)
    (%ensure-fl "flmod0" fl2)
    (call-with-values
      (lambda () (%fldiv0-and-mod0-raw fl1 fl2))
      (lambda (q r) r)))

  (define (flnumerator fl)
    (%ensure-fl "flnumerator" fl)
    (cond
      ((not (= fl fl)) %nan)
      ((flinfinite? fl) fl)
      ((= fl 0.0) fl)
      (else (inexact (numerator (exact fl))))))

  (define (fldenominator fl)
    (%ensure-fl "fldenominator" fl)
    (cond
      ((not (= fl fl)) %nan)
      ((flinfinite? fl) 1.0)
      ((= fl 0.0) 1.0)
      (else (inexact (denominator (exact fl))))))

  ;; Elementary IEEE-754 binary64 transcendental functions
  (define (%sqrt-pos x)
    (if (or (not (= x x)) (flinfinite? x))
        x
        (let scale ((v x) (k 0))
          (cond
            ((< v 0.25) (scale (real-part (* v 4.0)) (- k 1)))
            ((>= v 1.0) (scale (real-part (* v 0.25)) (+ k 1)))
            (else
             (let iter ((g (real-part (* 0.5 (+ 1.0 v)))) (n 0))
               (if (= n 9)
                   (let rescale ((r g) (m k))
                     (cond
                       ((> m 0) (rescale (real-part (* r 2.0)) (- m 1)))
                       ((< m 0) (rescale (real-part (* r 0.5)) (+ m 1)))
                       (else r)))
                   (iter (real-part (* 0.5 (+ g (real-part (/ v g))))) (+ n 1)))))))))

  (define (flsqrt fl)
    (%ensure-fl "flsqrt" fl)
    (cond
      ((not (= fl fl)) %nan)
      ((= fl 0.0) fl)
      ((< fl 0.0) %nan)
      (else (%sqrt-pos fl))))

  (define flexp
    (let ((ln2 0.6931471805599453)
          (ln2-hi 0.6931471803691238)
          (ln2-lo 1.9082149292705877e-10))
      (lambda (x)
        (%ensure-fl "flexp" x)
        (cond
          ((not (= x x)) %nan)
          ((> x 709.782712893384) %pos-inf)
          ((< x -745.1332191019412) 0.0)
          (else
           (let* ((k (exact (flround (/ x ln2))))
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
                     (series (+ i 1) next-term (+ sum next-term)))))))))))

  (define %fllog1
    (let ((ln2-hi 0.6931471803691238)
          (ln2-lo 1.9082149292705877e-10)
          (sqrt2 1.4142135623730951)
          (sqrt0.5 0.7071067811865476))
      (lambda (x)
        (cond
          ((not (= x x)) %nan)
          ((< x 0.0) %nan)
          ((= x 0.0) %neg-inf)
          ((flinfinite? x) %pos-inf)
          (else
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
                                (+ sum (real-part (/ pow (inexact i))))))))))))))))

  (define fllog
    (case-lambda
      ((fl)
       (%ensure-fl "fllog" fl)
       (%fllog1 fl))
      ((fl1 fl2)
       (%ensure-fl "fllog" fl1)
       (%ensure-fl "fllog" fl2)
       (/ (%fllog1 fl1) (%fllog1 fl2)))))

  (define (%sin-core r)
    (let ((r2 (- (real-part (* r r)))))
      (let series ((i 3) (term r) (sum r))
        (if (> i 21)
            sum
            (let ((nxt (real-part (/ (real-part (* term r2)) (inexact (* (- i 1) i))))))
              (series (+ i 2) nxt (+ sum nxt)))))))

  (define (%cos-core r)
    (let ((r2 (- (real-part (* r r)))))
      (let series ((i 2) (term 1.0) (sum 1.0))
        (if (> i 20)
            sum
            (let ((nxt (real-part (/ (real-part (* term r2)) (inexact (* (- i 1) i))))))
              (series (+ i 2) nxt (+ sum nxt)))))))

  (define flsin
    (let ((pio2-1 1.5707963267341256)
          (pio2-2 6.077100506506192e-11)
          (pio2-3 -1.9469503569952735e-21))
      (lambda (x)
        (%ensure-fl "flsin" x)
        (cond
          ((not (flfinite? x)) %nan)
          ((= x 0.0) x)
          (else
           (let* ((k (exact (flround (/ x %pi/2))))
                  (kf (inexact k))
                  (r (- (- (- x (real-part (* kf pio2-1))) (real-part (* kf pio2-2))) (real-part (* kf pio2-3))))
                  (q (mod k 4)))
             (cond
               ((= q 0) (%sin-core r))
               ((= q 1) (%cos-core r))
               ((= q 2) (- (%sin-core r)))
               (else (- (%cos-core r))))))))))

  (define flcos
    (let ((pio2-1 1.5707963267341256)
          (pio2-2 6.077100506506192e-11)
          (pio2-3 -1.9469503569952735e-21))
      (lambda (x)
        (%ensure-fl "flcos" x)
        (if (not (flfinite? x))
            %nan
            (let* ((k (exact (flround (/ x %pi/2))))
                   (kf (inexact k))
                   (r (- (- (- x (real-part (* kf pio2-1))) (real-part (* kf pio2-2))) (real-part (* kf pio2-3))))
                   (q (mod k 4)))
              (cond
                ((= q 0) (%cos-core r))
                ((= q 1) (- (%sin-core r)))
                ((= q 2) (- (%cos-core r)))
                (else (%sin-core r))))))))

  (define (fltan x)
    (%ensure-fl "fltan" x)
    (cond
      ((not (flfinite? x)) %nan)
      ((= x 0.0) x)
      (else (real-part (/ (flsin x) (flcos x))))))

  (define (%atan-pos x)
    (if (flinfinite? x)
        %pi/2
        (let* ((inv? (> x 1.0))
               (y (if inv? (real-part (/ 1.0 x)) x)))
          (let halve ((v y) (mult 1.0))
            (if (> v 0.25)
                (halve (real-part (/ v (+ 1.0 (%sqrt-pos (+ 1.0 (real-part (* v v)))))))
                       (real-part (* 2.0 mult)))
                (let ((v2 (- (real-part (* v v)))))
                  (let series ((i 1) (pow v) (sum 0.0))
                    (if (> i 25)
                        (let ((res (real-part (* mult sum))))
                          (if inv? (- %pi/2 res) res))
                        (series (+ i 2)
                                (real-part (* pow v2))
                                (+ sum (real-part (/ pow (inexact i)))))))))))))

  (define flatan
    (case-lambda
      ((y)
       (%ensure-fl "flatan" y)
       (cond
         ((not (= y y)) %nan)
         ((= y 0.0) y)
         ((> y 0.0) (%atan-pos y))
         (else (- (%atan-pos (- y))))))
      ((y x)
       (%ensure-fl "flatan" y)
       (%ensure-fl "flatan" x)
       (cond
         ((or (not (= y y)) (not (= x x))) %nan)
         ((and (= y 0.0) (= x 0.0))
          (if (%neg-zero? x)
              (if (%neg-zero? y) (- %pi) %pi)
              y))
         ((and (flinfinite? x) (flinfinite? y))
          (let ((q (/ %pi 4.0)))
            (if (> x 0.0)
                (if (> y 0.0) q (- q))
                (if (> y 0.0) (* 3.0 q) (* -3.0 q)))))
         ((> x 0.0)
          (if (= y 0.0) y (flatan (real-part (/ y x)))))
         ((< x 0.0)
          (if (= y 0.0)
              (if (%neg-zero? y) (- %pi) %pi)
              (if (> y 0.0)
                  (+ %pi (flatan (real-part (/ y x))))
                  (- (flatan (real-part (/ y x))) %pi))))
         ((> y 0.0) %pi/2)
         ((< y 0.0) (- %pi/2))
         (else %nan)))))

  (define (flasin x)
    (%ensure-fl "flasin" x)
    (cond
      ((or (not (flfinite? x)) (> (abs x) 1.0)) %nan)
      ((= x 0.0) x)
      ((> (abs x) 0.7)
       (let* ((ax (abs x))
              (v (- %pi/2 (flatan (real-part (/ (%sqrt-pos (- 1.0 (real-part (* ax ax)))) ax))))))
         (if (< x 0.0) (- v) v)))
      (else
       (flatan (real-part (/ x (%sqrt-pos (- 1.0 (real-part (* x x))))))))))

  (define (flacos x)
    (%ensure-fl "flacos" x)
    (cond
      ((or (not (flfinite? x)) (> (abs x) 1.0)) %nan)
      ((= x -1.0) %pi)
      ((= x 1.0) 0.0)
      (else
       (real-part (* 2.0 (flatan (%sqrt-pos (real-part (/ (- 1.0 x) (+ 1.0 x))))))))))

  (define (flexpt x y)
    (%ensure-fl "flexpt" x)
    (%ensure-fl "flexpt" y)
    (cond
      ((= y 0.0) 1.0)
      ((= x 1.0) 1.0)
      ((or (not (= x x)) (not (= y y))) %nan)
      ((= x 0.0)
       (if (> y 0.0)
           (if (and (%neg-zero? x) (flinteger? y) (odd? y)) %neg-zero 0.0)
           (if (and (%neg-zero? x) (flinteger? y) (odd? y)) %neg-inf %pos-inf)))
      ((= x -1.0)
       (if (flinfinite? y)
           1.0
           (if (flinteger? y)
               (if (odd? y) -1.0 1.0)
               %nan)))
      ((flinfinite? y)
       (let ((ax (abs x)))
         (cond
           ((< ax 1.0) (if (> y 0.0) 0.0 %pos-inf))
           ((> ax 1.0) (if (> y 0.0) %pos-inf 0.0))
           (else 1.0))))
      ((flinfinite? x)
       (cond
         ((> x 0.0) (if (> y 0.0) %pos-inf 0.0))
         ((flinteger? y)
          (if (> y 0.0)
              (if (odd? y) %neg-inf %pos-inf)
              (if (odd? y) %neg-zero 0.0)))
         (else (if (> y 0.0) %pos-inf 0.0))))
      ((< x 0.0)
       (if (flinteger? y)
           (if (<= (abs y) 64.0)
               (let loop ((base x) (e (exact (abs y))) (acc 1.0))
                 (cond
                   ((= e 0) (if (< y 0.0) (real-part (/ 1.0 acc)) acc))
                   ((even? e) (loop (real-part (* base base)) (div e 2) acc))
                   (else (loop base (- e 1) (real-part (* acc base))))))
               (let ((mag (flexp (real-part (* y (%fllog1 (- x)))))))
                 (if (odd? y) (- mag) mag)))
           %nan))
      ((and (flinteger? y) (<= (abs y) 64.0))
       (let loop ((base x) (e (exact (abs y))) (acc 1.0))
         (cond
           ((= e 0) (if (< y 0.0) (real-part (/ 1.0 acc)) acc))
           ((even? e) (loop (real-part (* base base)) (div e 2) acc))
           (else (loop base (- e 1) (real-part (* acc base)))))))
      (else
       (flexp (real-part (* y (%fllog1 x))))))))

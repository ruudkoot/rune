;;;; ANSI Common Lisp Chapter 12: Numbers tests (M14).
;;;; Differential suite across rlisp (ClInterp, runevm -O0/-O2 --jit=off/all,
;;;; runevm-stack), SBCL, and CLISP.

(defun show (label val)
  (write-string label)
  (write-string ": ")
  (prin1 val)
  (terpri))

(defun nearp (a b tol)
  (<= (abs (- a b)) tol))

;;; 1. Numeric constants & bounds
(defun test-ch12-1 ()
(show "fixnum-bounds"
      (list (integerp most-positive-fixnum)
            (integerp most-negative-fixnum)
            (>= most-positive-fixnum 32767)
            (<= most-negative-fixnum -32768)
            (< most-negative-fixnum most-positive-fixnum)))

(show "pi-approx" (nearp pi 3.141592653589793d0 1.0d-10))

(show "float-epsilons"
      (list (floatp short-float-epsilon)
            (floatp single-float-epsilon)
            (floatp double-float-epsilon)
            (floatp long-float-epsilon)
            (not (= (+ 1.0f0 single-float-epsilon) 1.0f0))
            (not (= (- 1.0f0 single-float-negative-epsilon) 1.0f0))
            (not (= (+ 1.0d0 double-float-epsilon) 1.0d0))
            (not (= (- 1.0d0 double-float-negative-epsilon) 1.0d0))
            (and (< 0.0f0 least-positive-single-float)
                 (<= least-positive-single-float least-positive-normalized-single-float)
                 (< least-positive-normalized-single-float most-positive-single-float))
            (and (< most-negative-single-float least-negative-normalized-single-float)
                 (<= least-negative-normalized-single-float least-negative-single-float)
                 (< least-negative-single-float 0.0f0))
            (and (< 0.0d0 least-positive-double-float)
                 (<= least-positive-double-float least-positive-normalized-double-float)
                 (< least-positive-normalized-double-float most-positive-double-float))
            (and (< most-negative-double-float least-negative-normalized-double-float)
                 (<= least-negative-normalized-double-float least-negative-double-float)
                 (< least-negative-double-float 0.0d0))))
)

;;; 2. Arithmetic, variadic comparisons, predicates, contagion, constructors
(defun test-ch12-2a ()
(show "arith-variadic"
      (list (+) (+ 5) (+ 1 2 3 4)
            (- 7) (- 10 3 2)
            (*) (* 6) (* 2 3 4)
            (/ 2) (/ 24 3 2)
            (1+ 9) (1- 9)))

(show "funcall-arith"
      (list (funcall #'+ 1 2 3)
            (funcall #'- 10 4)
            (funcall #'* 3 4 5)
            (funcall #'/ 12 3 2)
            (funcall #'1+ 41)
            (funcall #'1- 43)))

(show "ratio-bignum"
      (list (+ 1/3 2/3)
            (- 3/4 1/2)
            (* 2/3 9/4)
            (/ 3 4)
            (numerator -6/8)
            (denominator -6/8)
            (numerator 7)
            (denominator 7)
            (+ (expt 2 70) (expt 2 70))))

(show "cmp-variadic"
      (list (= 5) (= 3 3.0f0 3.0d0 #C(3 0)) (= 1 1 2)
            (/= 1) (/= 1 2 3) (/= 1 2 1)
            (< 5) (< 1 2 3 4) (< 1 3 2)
            (> 5) (> 4 3 2 1)
            (<= 1 2 2 3)
            (>= 3 2 2 1)))

(show "predicates"
      (list (zerop 0) (zerop 0.0d0) (zerop #C(0 0)) (zerop 1)
            (plusp 3) (plusp 0) (plusp -1)
            (minusp -3) (minusp 0) (minusp 1)
            (evenp 0) (evenp -4) (evenp 3)
            (oddp 7) (oddp -3) (oddp 4)))

(show "min-max-contagion"
      (list (min 3 1 4 2)
            (max 3 1 4 2)
            (min 5)
            (max 5)
            (= (min 1 2.0f0) 1)
            (floatp (max 1 2.0d0))
            (= (min 2 1.5f0 3.0d0) 1.5d0)
            (nearp (min 2 1.5f0 3.0d0) 1.5d0 1.0d-6)
            (typep (max 1 2.0f0 3.0d0) 'double-float)))
)

(defun test-ch12-2b ()
(show "complex-parts"
      (list (complex 3 4)
            (complex 5 0)
            (complexp (complex 1.0f0 0.0f0))
            (realpart #C(3 4))
            (imagpart #C(3 4))
            (realpart 7)
            (imagpart 7)
            (conjugate #C(3 4))
            (conjugate 9)
            (= (abs #C(3 4)) 5)
            (abs -42)
            (abs -3/4)
            (signum -10)
            (signum 0)
            (signum 5.0d0)
            (nearp (realpart (signum #C(3.0d0 4.0d0))) 0.6d0 1.0d-10)
            (nearp (imagpart (signum #C(3.0d0 4.0d0))) 0.8d0 1.0d-10)
            (nearp (phase #C(0.0d0 1.0d0)) (/ pi 2.0d0) 1.0d-10)
            (nearp (phase -1.0d0) pi 1.0d-10)
            (nearp (realpart (cis 0.0d0)) 1.0d0 1.0d-10)
            (nearp (imagpart (cis 0.0d0)) 0.0d0 1.0d-10)))

(show "float-rational-conv"
      (list (float 3)
            (float 1/2 0.0d0)
            (typep (float 1.5d0 1.0f0) 'single-float)
            (typep (float 1.5f0 1.0d0) 'double-float)
            (rational 0.5)
            (rational -2.25d0)
            (rationalize 0.5)
            (= (rationalize 0.1d0) 1/10)))
)

;;; 3. 2-value division, mod, rem, gcd, lcm, isqrt
(defun test-ch12-3 ()
(show "div-round-1"
      (list (multiple-value-list (floor 7 3))
            (multiple-value-list (floor -7 3))
            (multiple-value-list (floor 7 -3))
            (multiple-value-list (floor -7 -3))
            (multiple-value-list (ceiling 7 3))
            (multiple-value-list (ceiling -7 3))))

(show "div-round-2"
      (list (multiple-value-list (truncate -7 3))
            (multiple-value-list (truncate 7 -3))
            (multiple-value-list (round 5 2))
            (multiple-value-list (round 7 2))
            (multiple-value-list (round -5 2))
            (multiple-value-list (round -7 2))))

(show "fdiv-round"
      (list (multiple-value-list (ffloor -7 3))
            (multiple-value-list (fceiling 7 3))
            (multiple-value-list (ftruncate -7 3))
            (multiple-value-list (fround 5 2))
            (multiple-value-list (fround 7 2))
            (typep (nth-value 0 (ffloor 7.0d0 3)) 'double-float)
            (= (mod -7 3) 2)
            (= (rem -7 3) -1)
            (mod 5/2 1)
            (rem -5/2 1)))

(show "gcd-lcm-isqrt"
      (list (gcd)
            (gcd -12)
            (gcd 12 18 24)
            (lcm)
            (lcm -4)
            (lcm 4 6 10)
            (lcm 0 5)
            (isqrt 0)
            (isqrt 1)
            (isqrt 99)
            (isqrt 100)
            (isqrt (expt 2 40))))
)

;;; 4. Transcendental & hyperbolic functions + §12.1.5.3 branch cuts
(defun test-ch12-4 ()
(show "transcendental-1"
      (list (= (sqrt 0) 0)
            (= (sqrt 16) 4)
            (= (sqrt 9/4) 3/2)
            (nearp (sqrt 2.0d0) 1.4142135623730951d0 1.0d-10)
            (nearp (imagpart (sqrt -4.0d0)) 2.0d0 1.0d-10)
            (expt 2 10)
            (expt 2 -3)
            (expt 0 0)
            (= (expt 0.0d0 0) 1)
            (nearp (expt 2.0d0 0.5d0) 1.4142135623730951d0 1.0d-10)
            (nearp (exp 0.0d0) 1.0d0 1.0d-10)
            (nearp (exp 1.0d0) 2.718281828459045d0 1.0d-10)
            (nearp (log 1.0d0) 0.0d0 1.0d-10)
            (nearp (log 8.0d0 2.0d0) 3.0d0 1.0d-10)))

(show "transcendental-2"
      (list (nearp (sin 0.0d0) 0.0d0 1.0d-10)
            (nearp (cos 0.0d0) 1.0d0 1.0d-10)
            (nearp (+ (* (sin 0.7d0) (sin 0.7d0)) (* (cos 0.7d0) (cos 0.7d0))) 1.0d0 1.0d-10)
            (nearp (tan 0.5d0) (/ (sin 0.5d0) (cos 0.5d0)) 1.0d-10)
            (nearp (asin 0.5d0) (/ pi 6.0d0) 1.0d-10)
            (nearp (acos 0.5d0) (/ pi 3.0d0) 1.0d-10)
            (nearp (atan 1.0d0) (/ pi 4.0d0) 1.0d-10)
            (nearp (atan 1.0d0 -1.0d0) (* 0.75d0 pi) 1.0d-10)
            (nearp (atan -1.0d0 -1.0d0) (* -0.75d0 pi) 1.0d-10)
            (nearp (sinh 1.0d0) 1.1752011936438014d0 1.0d-10)
            (nearp (cosh 1.0d0) 1.5430806348152437d0 1.0d-10)
            (nearp (tanh 1.0d0) 0.7615941559557649d0 1.0d-10)
            (nearp (asinh 1.0d0) 0.881373587019543d0 1.0d-10)
            (nearp (acosh 2.0d0) 1.3169578969248166d0 1.0d-10)
            (nearp (atanh 0.5d0) 0.5493061443340548d0 1.0d-10)))

(show "branch-cuts"
      (list (complexp (acos 2.0d0))
            (< (imagpart (acos 2.0d0)) 0)
            (complexp (asin 2.0d0))
            (> (imagpart (asin 2.0d0)) 0)
            (complexp (atanh 2.0d0))
            (nearp (imagpart (log -1.0d0)) pi 1.0d-10)
            (nearp (imagpart (sqrt #C(-1.0d0 0.0d0))) 1.0d0 1.0d-10)))
)

;;; 5. Bitwise, BOOLE, ASH, BYTE, LDB, DPB, SETF LDB/MASK-FIELD
(defun test-ch12-5 ()
(show "boole-all"
      (mapcar (lambda (op) (boole op 10 12))
              (list boole-clr boole-set boole-1 boole-2
                    boole-c1 boole-c2 boole-and boole-ior
                    boole-xor boole-eqv boole-nand boole-nor
                    boole-andc1 boole-andc2 boole-orc1 boole-orc2)))

(show "logops-1"
      (list (logand) (logand 15 6 3)
            (logior) (logior 1 2 4)
            (logxor) (logxor 12 10)
            (logeqv) (logeqv 12 10)
            (lognand 12 10)
            (lognor 12 10)
            (logandc1 12 10)
            (logandc2 12 10)
            (logorc1 12 10)
            (logorc2 12 10)
            (lognot 0) (lognot -1)))

(show "logops-2"
      (list (logtest 5 4) (logtest 5 2)
            (logbitp 0 5) (logbitp 1 5) (logbitp 100 -1)
            (logcount 0) (logcount -1) (logcount 13) (logcount -5)
            (integer-length 0) (integer-length -1) (integer-length 8) (integer-length -8)
            (ash 1 10) (ash 1024 -3) (ash -8 -1)
            (= (ash (ash 1 70) -70) 1)))

(show "byte-ops"
      (let ((bs (byte 4 4)))
        (list (byte-size bs)
              (byte-position bs)
              (ldb bs #xAB)
              (ldb (byte 0 4) #xAB)
              (ldb-test bs #xAB)
              (ldb-test bs #x0B)
              (mask-field bs #xAB)
              (dpb 5 bs #xAB)
              (deposit-field #x50 bs #xAB))))

(let ((cnt 0)
      (box (list #x1234)))
  (setf (ldb (byte 4 4) (car (progn (setq cnt (1+ cnt)) box))) #xA)
  (incf (ldb (byte 4 8) (car (progn (setq cnt (1+ cnt)) box))))
  (let ((r1 (car box)))
    (setf (mask-field (byte 4 0) (car (progn (setq cnt (1+ cnt)) box))) #x0F)
    (show "setf-byte" (list r1 (car box) cnt))))
)

;;; 6. Float inspection & random
(defun test-ch12-6 ()
(show "float-inspect-1"
      (list (float-radix 1.0f0)
            (float-radix 1.0d0)
            (float-digits 1.0f0)
            (float-digits 1.0d0)
            (float-precision 0.0d0)
            (float-precision 1.5d0)
            (float-sign -3.0d0)
            (float-sign -3.0f0 5.0d0)))

(show "float-inspect-2"
      (list (multiple-value-list (decode-float 1.5d0))
            (multiple-value-list (decode-float -0.5f0))
            (multiple-value-list (integer-decode-float 1.5d0))))

(show "float-inspect-3"
      (list (scale-float 1.5d0 3)
            (scale-float 6.0f0 -2)))

(show "random-ops"
      (let* ((s1 (make-random-state nil))
             (s2 (make-random-state s1))
             (s3 (make-random-state t))
             (a (random 1000 s1))
             (b (random 1000 s2))
             (f (random 10.0d0 s1)))
        (list (random-state-p *random-state*)
              (random-state-p s1)
              (random-state-p s3)
              (random-state-p 42)
              (= a b)
              (and (integerp a) (>= a 0) (< a 1000))
              (and (typep f 'double-float) (>= f 0.0d0) (< f 10.0d0)))))
)

(test-ch12-1)
(test-ch12-2a)
(test-ch12-2b)
(test-ch12-3)
(test-ch12-4)
(test-ch12-5)
(test-ch12-6)

;;;; ANSI Common Lisp Chapter 4: Types and Classes tests (M12).
;;;; Verified across ClInterp, compiled runevm (-O0/-O2, --jit=off/all),
;;;; runevm-stack, SBCL 2.2.9, and CLISP 2.49.93 -ansi.
;;;;
;;;; Note on documented ANSI readings (tests/cl/readings.md):
;;;; - Float tower: rlisp (D9) and SBCL use a 2-float lattice
;;;;   (SHORT-FLOAT = SINGLE-FLOAT, DOUBLE-FLOAT = LONG-FLOAT);
;;;;   CLISP distinguishes all 4 float formats.
;;;; - UPGRADED-COMPLEX-PART-TYPE: rlisp has 5 canonical upgrades
;;;;   (RATIONAL, SINGLE-FLOAT, DOUBLE-FLOAT, FLOAT, REAL); SBCL/CLISP keep INTEGER.
;;;; - TYPE-OF "abc": rlisp and SBCL return (SIMPLE-ARRAY CHARACTER (3));
;;;;   CLISP returns (SIMPLE-BASE-STRING 3).

(defun show (label val)
  (write-string label)
  (write-string ": ")
  (prin1 val)
  (terpri))

(defun show-sub (label t1 t2)
  (show label (multiple-value-list (subtypep t1 t2))))

;;; Predicate for SATISFIES runtime TYPEP tests (uses only boot/control primitives).
(defun ch04-posp (x)
  (and (integerp x) (> x 0)))
(setf (fdefinition 'ch04-posp) #'ch04-posp)

;;; 1. DEFTYPE (CLHS 3.4.8 macro lambda list with * defaults, &optional, &key, &whole)
(deftype ch04-byte8 () '(unsigned-byte 8))
(deftype ch04-bounded (&optional (lo '*) (hi '*)) (list 'integer lo hi))
(deftype ch04-pair (&key (lo 0) (hi 10))
  (list 'cons (list 'integer lo hi) (list 'integer lo hi)))
(deftype ch04-whole (&whole w a &optional (b 5))
  (declare (ignore w))
  (list 'integer a b))

(show "deftype-byte8" (list (typep 255 'ch04-byte8) (typep 256 'ch04-byte8)))
(show "deftype-opt-0" (list (typep -5 '(ch04-bounded)) (typep "x" '(ch04-bounded))))
(show "deftype-opt-1" (list (typep 0 '(ch04-bounded 0)) (typep -1 '(ch04-bounded 0))))
(show "deftype-opt-2" (list (typep 5 '(ch04-bounded * 10)) (typep 11 '(ch04-bounded * 10))))
(show "deftype-key" (list (typep '(3 . 8) '(ch04-pair :hi 8))
                          (typep '(3 . 9) '(ch04-pair :hi 8))))
(show "deftype-whole" (list (typep 4 '(ch04-whole 1)) (typep 6 '(ch04-whole 1))))
(show-sub "deftype-sub" 'ch04-byte8 '(integer 0 255))
(show-sub "deftype-sub-rev" '(integer 0 255) 'ch04-byte8)

;;; 2. SUBTYPEP: Numeric tower & intervals
(show-sub "sub-fixnum-int" 'fixnum 'integer)
(show-sub "sub-bignum-int" 'bignum 'integer)
(show-sub "sub-disj-fix-big" '(and bignum fixnum) nil)
(show-sub "sub-int-cover" 'integer '(or fixnum bignum))
(show-sub "sub-int-0-10-20" '(integer 0 10) '(integer 0 20))
(show-sub "sub-int-hole-1"
  '(and integer (not (integer 0 10)))
  '(or (integer * -1) (integer 11 *)))
(show-sub "sub-int-hole-2"
  '(or (integer * -1) (integer 11 *))
  '(and integer (not (integer 0 10))))
(show-sub "sub-int-split-1" '(or (integer * 0) (integer 1 *)) 'integer)
(show-sub "sub-int-split-2" 'integer '(or (integer * 0) (integer 1 *)))
(show-sub "sub-int-empty-open" '(integer (0) (1)) nil)
(show-sub "sub-int-empty-inv" '(integer 5 3) nil)
(show-sub "sub-rat-open-not-int" '(rational (0) (1)) 'integer)
(show-sub "sub-int-and-rat-open" '(and integer (rational (0) (1))) nil)
(show-sub "sub-mod-8" '(mod 8) '(integer 0 7))
(show-sub "sub-mod-8-rev" '(integer 0 7) '(mod 8))
(show-sub "sub-s8" '(signed-byte 8) '(integer -128 127))
(show-sub "sub-u8" '(unsigned-byte 8) '(integer 0 255))
(show-sub "sub-bit-mem" 'bit '(member 0 1))
(show-sub "sub-mem-bit" '(member 0 1) 'bit)

;;; 3. SUBTYPEP: Floats & Complex
(show-sub "sub-sf-df" 'single-float 'double-float)
(show-sub "sub-real-cover" 'real '(or rational float))
(show-sub "sub-real-cover-rev" '(or rational float) 'real)
(show-sub "sub-sf-empty-open" '(single-float (0.0f0) (0.0f0)) nil)
(show-sub "sub-sf-sub" '(single-float 0.0f0 1.0f0) '(single-float 0.0f0 2.0f0))
(show-sub "sub-cpx-sf-df" '(complex single-float) '(complex double-float))
(show-sub "sub-cpx-fix-rat" '(complex fixnum) '(complex rational))
(show-sub "sub-num-cover" 'number '(or real complex))
(show-sub "sub-num-cover-rev" '(or real complex) 'number)

;;; 4. SUBTYPEP: Cons, Symbol, Char, Array, Sequence
(show-sub "sub-cons-cov" '(cons fixnum symbol) '(cons integer symbol))
(show-sub "sub-cons-nil-car" '(cons nil t) nil)
(show-sub "sub-cons-nil-cdr" '(cons t nil) nil)
(show-sub "sub-cons-meet-1" '(and (cons integer t) (cons t symbol)) '(cons integer symbol))
(show-sub "sub-cons-meet-2" '(cons integer symbol) '(and (cons integer t) (cons t symbol)))
(show-sub "sub-list-cover-1" 'list '(or null cons))
(show-sub "sub-list-cover-2" '(or null cons) 'list)
(show-sub "sub-null-sym" 'null 'symbol)
(show-sub "sub-kw-sym" 'keyword 'symbol)
(show-sub "sub-null-kw-disj" '(and null keyword) nil)
(show-sub "sub-bool-mem-1" 'boolean '(member nil t))
(show-sub "sub-bool-mem-2" '(member nil t) 'boolean)
(show-sub "sub-stdchar-base" 'standard-char 'base-char)
(show-sub "sub-base-char" 'base-char 'character)
(show-sub "sub-sstr-str" 'simple-string 'string)
(show-sub "sub-sbv-bv" 'simple-bit-vector 'bit-vector)
(show-sub "sub-sv-arr-1" 'simple-vector '(simple-array t (*)))
(show-sub "sub-sv-arr-2" '(simple-array t (*)) 'simple-vector)
(show-sub "sub-seq-vec-1" '(and sequence (not list)) 'vector)
(show-sub "sub-seq-vec-2" 'vector '(and sequence (not list)))

;;; 5. SUBTYPEP: MEMBER, EQL, SATISFIES, Conditions, Functions
(show-sub "sub-mem-int-1" '(member 1 2 3) '(integer 1 3))
(show-sub "sub-mem-int-2" '(integer 1 3) '(member 1 2 3))
(show-sub "sub-hole-mem-1" '(and (integer 1 3) (not (eql 2))) '(member 1 3))
(show-sub "sub-hole-mem-2" '(member 1 3) '(and (integer 1 3) (not (eql 2))))
(show-sub "sub-eql-nil-1" '(eql nil) 'null)
(show-sub "sub-eql-nil-2" 'null '(eql nil))
(show-sub "sub-eql-cpx" '(eql #c(1 2)) '(complex rational))
(show-sub "sub-sat-uncertain" '(satisfies ch04-posp) 'integer)
(show-sub "sub-sat-nil-bot" '(and (satisfies ch04-posp) nil) nil)
(show-sub "sub-nil-sat" nil '(satisfies ch04-posp))
(show-sub "sub-sat-lem" t '(or (satisfies ch04-posp) (not (satisfies ch04-posp))))
(show-sub "sub-sat-and-fix" '(and (satisfies ch04-posp) fixnum) 'integer)
(show-sub "sub-serr-err" 'simple-error 'error)
(show-sub "sub-err-ser" 'error 'serious-condition)
(show-sub "sub-ser-cond" 'serious-condition 'condition)
(show-sub "sub-err-warn" 'error 'warning)
(show-sub "sub-err-and-warn" '(and error warning) nil)
(show-sub "sub-cfun-fun" 'compiled-function 'function)

;;; 6. TYPEP
(show "tp-int-open" (list (typep 0 '(integer (0) 5))
                          (typep 1 '(integer (0) 5))
                          (typep 5 '(integer (0) 5))))
(show "tp-not-or" (list (typep 'foo '(and symbol (not null)))
                        (typep nil '(and symbol (not null)))))
(show "tp-cons" (list (typep '(5 . :k) '(cons fixnum keyword))
                      (typep '(5 . 6) '(cons fixnum keyword))))
(show "tp-sat" (list (typep 7 '(and integer (satisfies ch04-posp)))
                     (typep -3 '(and integer (satisfies ch04-posp)))))
(show "tp-arr" (list (typep "abc" '(simple-string 3))
                     (typep #*101 '(bit-vector 3))
                     (typep #(1 2) '(simple-vector 2))))
(show "tp-cpx" (list (typep #c(1 2) '(complex rational))
                     (typep #c(1.0d0 2.0d0) '(complex double-float))))

;;; 7. TYPE-OF (portably exact + subtype check for integer/string)
(show "typeof-0" (type-of 0))
(show "typeof-1" (type-of 1))
(show "typeof-42-sub" (multiple-value-list (subtypep (type-of 42) 'fixnum)))
(show "typeof-t" (type-of t))
(show "typeof-nil" (type-of nil))
(show "typeof-kw" (type-of :kw))
(show "typeof-sym" (type-of 'ch04-sym))
(show "typeof-cons" (type-of '(1 . 2)))
(show "typeof-ratio" (type-of 3/4))
(show "typeof-sf" (type-of 1.5f0))
(show "typeof-df" (type-of 2.5d0))
(show "typeof-char" (type-of #\A))
(show "typeof-str-sub" (multiple-value-list (subtypep (type-of "abc") '(simple-string 3))))

;;; 8. COERCE
(show "coerce-df" (coerce 3 'double-float))
(show "coerce-sf-p" (typep (coerce 3 'single-float) 'single-float))
(show "coerce-cpx-real" (coerce 5 'complex))
(show "coerce-cpx-sf" (coerce 3 '(complex single-float)))
(show "coerce-cpx-df" (coerce 3 '(complex double-float)))
(show "coerce-char-sym" (coerce 'a 'character))
(show "coerce-char-str" (coerce "Z" 'character))
(show "coerce-list" (coerce #(1 2 3) 'list))
(show "coerce-sv" (let ((v (coerce '(10 20 30) 'simple-vector)))
                    (list (typep v 'simple-vector) (svref v 0) (svref v 2))))

;;; 9. UPGRADED-ARRAY-ELEMENT-TYPE & UPGRADED-COMPLEX-PART-TYPE
(show "uaet-bit" (upgraded-array-element-type 'bit))
(show "uaet-char" (upgraded-array-element-type 'character))
(show "uaet-t" (upgraded-array-element-type t))
(show "ucpt-sf" (upgraded-complex-part-type 'single-float))
(show "ucpt-df" (upgraded-complex-part-type 'double-float))

;;; 10. CHECK-TYPE & THE
(let ((x 10))
  (check-type x (integer 0 20))
  (show "check-type-ok" x))
(show "the-fixnum" (the fixnum (+ 10 20)))
(show "the-values" (multiple-value-list (the (values fixnum symbol) (values 7 'ok))))

;;; 11. 2-float reading checks (rlisp + SBCL agree; CLISP 4-float differs cleanly)
(show-sub "reading-short-single" 'short-float 'single-float)
(show-sub "reading-double-long" 'double-float 'long-float)

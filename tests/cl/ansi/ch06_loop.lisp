;;;; ANSI Common Lisp Chapter 6: Extended & Simple LOOP Conformance Tests (M13).
;;;; Must produce identical output across ClInterp, runevm (-O0/-O2, --jit=off/all),
;;;; runevm-stack, SBCL 2.2.9, and CLISP 2.49.93 (-ansi).

(defun show (label val)
  (write-string label)
  (write-string ": ")
  (prin1 val)
  (terpri))

;;; 1. Simple LOOP
(let ((i 0)
      (acc nil))
  (show "simple-loop"
        (loop
          (incf i)
          (push i acc)
          (when (= i 4)
            (return (nreverse acc))))))

(show "simple-nested"
      (block outer
        (let ((i 0))
          (loop
            (incf i)
            (let ((j 0))
              (loop
                (incf j)
                (when (and (= i 2) (= j 3))
                  (return-from outer (list i j)))
                (when (= j 4)
                  (return nil))))))))

;;; 2. NAMED, RETURN, RETURN-FROM
(show "named-loop-return"
      (loop named outer
            for i from 1 to 4
            do (loop named inner
                     for j from 1 to 4
                     when (and (= i 2) (= j 3))
                     do (return-from outer (list i j)))))

(show "named-vs-nil-return"
      (list
       (loop named foo for i from 1 to 5 when (= i 3) return (* i 10))
       (block nil
         (loop named foo
               for i from 1 to 5
               do (when (= i 3) (return :outer-nil))))))

;;; 3. WITH (sequential, parallel AND, defaults, of-type, destructuring)
(show "with-seq"
      (loop with a = 2
            with b = (* a 10)
            with c = (+ a b)
            return (list a b c)))

(let ((a 999))
  (show "with-parallel"
        (loop with a = 5 and b = a
              return (list a b))))

(show "with-defaults-typed"
      (loop with u
            and i of-type integer
            and f of-type float
            and fx fixnum = 7
            return (list u i f fx)))

(show "with-destructuring"
      (loop with (a (b . c) nil d) = '(1 (2 . 3) 99 4)
            return (list a b c d)))

;;; 4. INITIALLY, FINALLY, LOOP-FINISH
(let ((log nil))
  (let ((res (loop for i from 1 to 3
                   initially (push (list :init1 i) log) (push :init2 log)
                   collect (* i 10)
                   finally (push (list :fin1 (not (null (member i '(3 4))))) log) (push :fin2 log))))
    (show "init-fin-normal" (list res (nreverse log)))))

(let ((log nil))
  (let ((res (loop for i from 1 to 0
                   initially (push (list :init0 i) log)
                   collect i
                   finally (push (list :fin0 i) log))))
    (show "init-fin-zero" (list res (nreverse log)))))

(let ((log nil))
  (let ((res (loop for i from 1 to 5
                   collect i
                   do (when (= i 3) (loop-finish))
                   finally (push (list :fin-lf i) log))))
    (show "loop-finish-body" (list res (nreverse log)))))

(let ((log nil))
  (let ((res (loop for i from 1 to 5
                   initially (push :init log) (loop-finish)
                   collect i
                   finally (push :fin log))))
    (show "loop-finish-init" (list res (nreverse log)))))

(let ((log nil))
  (let ((res (loop for i from 1 to 5
                   collect i
                   do (funcall (lambda () (when (= i 2) (loop-finish))))
                   finally (push :fin-esc log))))
    (show "loop-finish-closure" (list res (nreverse log)))))

(let ((ran-finally nil))
  (let ((res (loop for i from 1 to 5
                   when (= i 3) return (list :early i)
                   finally (setq ran-finally t))))
    (show "return-skips-finally" (list res ran-finally))))

(show "finally-return-mv"
      (multiple-value-list
       (loop for i from 1 to 3
             sum i into s
             finally (return (values s 'done)))))

;;; 5. FOR / AS Arithmetic drivers
(show "arith-from-to" (loop for i from 1 to 5 collect i))
(show "arith-upto-below"
      (list (loop for i from 1 upto 4 collect i)
            (loop for i from 1 below 4 collect i)
            (loop for i upfrom 2 below 5 collect i)))
(show "arith-down"
      (list (loop for i downfrom 5 to 2 collect i)
            (loop for i downfrom 5 downto 2 collect i)
            (loop for i downfrom 5 above 2 collect i)
            (loop for i from 5 downto 2 collect i)
            (loop for i from 5 above 2 collect i)))
(show "arith-no-from"
      (list (loop for i to 3 collect i)
            (loop for i upto 3 collect i)
            (loop for i below 3 collect i)))
(show "arith-by"
      (list (loop for i from 0 to 10 by 3 collect i)
            (loop for i downfrom 10 to 0 by 3 collect i)
            (loop for x from 0.0 to 1.0 by 0.25 collect x)
            (loop for x from 0.0d0 to 1.0d0 by 0.5d0 collect x)))
(show "arith-empty"
      (list (loop for i from 1 to 0 collect i)
            (loop for i from 5 below 5 collect i)
            (loop for i downfrom 1 to 5 collect i)
            (loop for i from 5 above 5 collect i)))
(let ((log nil))
  (let ((res (loop for x by (progn (push :by log) 2)
                   to (progn (push :to log) 6)
                   from (progn (push :from log) 1)
                   collect x)))
    (show "arith-eval-order-once" (list res (nreverse log)))))
(show "arith-unbounded"
      (loop for i upfrom 10
            when (= i 13) return i))

;;; 6. FOR / AS List drivers (IN / ON / BY)
(show "list-in" (loop for x in '(a b c d) collect x))
(show "list-in-empty" (loop for x in nil collect x))
(show "list-in-by" (loop for x in '(1 2 3 4 5) by #'cddr collect x))
(show "list-on" (loop for x on '(1 2 3) collect x))
(show "list-on-dotted" (loop for x on '(1 2 . 3) collect x))
(show "list-on-by" (loop for x on '(a b c d e) by (lambda (l) (cddr l)) collect (car x)))
(let ((cnt 0))
  (let ((res (loop for x in (progn (incf cnt) '(10 20 30))
                   by (progn (incf cnt) #'cdr)
                   collect x)))
    (show "list-eval-once" (list res cnt))))

;;; 7. FOR / AS Vector & String drivers (ACROSS)
(show "across-vec" (loop for x across #(10 20 30) collect x))
(show "across-vec-dyn" (loop for x across (vector 'a 'b 'c) collect x))
(show "across-vec-empty" (loop for x across #() collect x))
(show "across-str" (loop for c across "abc" collect c))
(show "across-str-empty" (loop for c across "" collect c))
(let ((cnt 0))
  (let ((res (loop for x across (progn (incf cnt) #(4 5 6)) sum x)))
    (show "across-eval-once" (list res cnt))))

;;; 8. FOR / AS = / THEN driver
(show "eq-only"
      (let ((k 0))
        (loop for x = (incf k) repeat 4 collect x)))
(show "eq-then"
      (loop for a = 1 then (* a 2)
            repeat 5
            collect a))
(show "eq-then-fib"
      (loop for a = 0 then b
            and b = 1 then (+ a b)
            repeat 7
            collect a))

;;; 9. Parallel AND vs Sequential FOR
(show "for-parallel-and"
      (loop for x = 1 then (+ x 10)
            and y = 2 then (+ x y)
            repeat 4
            collect (list x y)))

(show "for-parallel-shortest"
      (loop for i from 1 to 10
            and x in '(a b c)
            and c across "XYZT"
            collect (list i x c)))

(show "for-parallel-arith-eq"
      (let ((x 100))
        (list x
              (loop for x from 1 to 3
                    and y = 0 then x
                    collect (list x y)))))

(let ((log nil))
  (let ((res (loop for i from 1 to 0
                   for j = (push :should-not-run log)
                   collect j)))
    (show "for-seq-early-stop" (list res log))))

(show "for-seq-dep"
      (loop for i from 1 to 3
            for y in (list i (* i 10))
            collect (list i y)))

;;; 10. Destructuring and OF-TYPE
(show "destr-in"
      (loop for (a . b) in '((1 . 2) (3 . 4) (5 . 6))
            collect (+ a b)))
(show "destr-nested-nil-short"
      (loop for (a (b c) nil d) in '((1 (2 3) 99 4) (10 (20)) nil)
            collect (list a b c d)))
(show "destr-on"
      (loop for (a b) on '(1 2 3)
            collect (list a b)))
(show "destr-across"
      (loop for (a b) across #((1 2) (3 4))
            collect (+ a b)))
(show "destr-eq-then"
      (loop for (a . b) = '(1 . 10) then (cons (1+ a) (+ b 10))
            repeat 3
            collect (list a b)))
(show "of-type-simple"
      (loop for i fixnum from 1 to 3
            and f float = 1.0 then (+ f 0.5)
            collect (list i f)))
(show "of-type-explicit"
      (loop for i of-type integer from 1 to 3
            and (a b) of-type (integer symbol) in '((10 x) (20 y) (30 z))
            and (p . q) of-type (fixnum . fixnum) in '((1 . 2) (3 . 4) (5 . 6))
            and (u v) of-type fixnum in '((7 8) (9 10) (11 12))
            collect (list i a b p q u v)))

;;; 11. REPEAT
(show "repeat-pos" (loop repeat 4 collect 'x))
(show "repeat-main" (loop for i from 1 to 5 collect i repeat 3))
(show "repeat-zero" (loop repeat 0 collect 'x))
(show "repeat-neg" (loop repeat -5 collect 'x))
(let ((log nil))
  (let ((res (loop repeat 0
                   initially (push :rep0-init log)
                   collect 1
                   finally (push :rep0-fin log))))
    (show "repeat-zero-init-fin" (list res (nreverse log)))))
(let ((cnt 0))
  (let ((res (loop repeat (progn (incf cnt) 3) sum 2)))
    (show "repeat-eval-once" (list res cnt))))

;;; 12. WHILE, UNTIL, ALWAYS, NEVER, THEREIS
(show "while-until"
      (list (loop for i from 1 to 10 while (< i 5) collect i)
            (loop for i from 1 to 10 until (= i 5) collect i)))

(let ((fin-hit nil))
  (show "always-true"
        (list (loop for i from 1 to 4 always (< i 10) finally (setq fin-hit t))
              fin-hit)))
(let ((fin-hit nil))
  (show "always-false"
        (list (loop for i from 1 to 4 always (< i 3) finally (setq fin-hit t))
              fin-hit)))
(let ((fin-hit nil))
  (show "never-true"
        (list (loop for i from 1 to 4 never (> i 10) finally (setq fin-hit t))
              fin-hit)))
(let ((fin-hit nil))
  (show "never-false"
        (list (loop for i from 1 to 4 never (= i 3) finally (setq fin-hit t))
              fin-hit)))
(let ((fin-hit nil))
  (show "thereis-hit"
        (list (loop for x in '(nil nil 42 99) thereis x finally (setq fin-hit t))
              fin-hit)))
(let ((fin-hit nil))
  (show "thereis-miss"
        (list (loop for x in '(nil nil) thereis x finally (setq fin-hit t))
              fin-hit)))
(show "always-with-into"
      (let ((res nil))
        (list (loop for i from 1 to 3
                    collect i into xs
                    always (< i 10)
                    finally (setq res xs))
              res)))

;;; 13. Accumulations (COLLECT, APPEND, NCONC, COUNT, SUM, MAXIMIZE, MINIMIZE, INTO)
(show "accum-collect-append-nconc"
      (list (loop for i from 1 to 4 collecting i)
            (loop for x in '((1 2) nil (3) (4 5)) appending x)
            (loop for i from 1 to 3 nconcing (list i (* i 10)))))

(show "accum-count-sum-max-min"
      (list (loop for x in '(1 2 3 4 5) count (oddp x))
            (loop for x in '(1 2 3 4 5) summing x)
            (loop for x in '(-10 -3 -7 -20) maximizing x)
            (loop for x in '(10 3 7 20) minimizing x)
            (loop for x in nil sum x of-type float)))

(show "accum-shared-anon"
      (list (loop for x in '(1 2 3 4)
                  if (oddp x) collect x else append (list x (- x)))
            (loop for x in '(1 2 3)
                  count (oddp x) sum x)))

(show "accum-into-multi"
      (loop for x in '(1 -2 3 -4 5)
            collect x into all
            when (> x 0) sum x into pos-sum and count t into pos-cnt
            maximize x into mx
            minimize x into mn
            finally (return (list all pos-sum pos-cnt mx mn))))

(show "accum-into-read-mid"
      (loop for i from 1 to 3
            collect i into xs
            collect (copy-list xs)))

;;; 14. Conditionals (IF, WHEN, UNLESS, AND, ELSE, END, IT)
(show "cond-if-when-unless-and"
      (loop for i from 1 to 6
            if (evenp i)
              collect i into evens and sum i into esum
            else
              collect i into odds and sum i into osum
            end
            when (= i 1) do (setq esum esum)
            unless (zerop (mod i 3)) collect i into non3
            finally (return (list evens esum odds osum non3))))

(show "cond-nested-dangling-else"
      (list
       (loop for x in '(1 2 3 4)
             if (evenp x)
               if (> x 2) collect x else collect (- x)
             else collect (* x 10))
       (loop for x in '(1 2 3 4)
             if (evenp x)
               if (> x 2) collect x end
             else collect (* x 10) end)))

(show "cond-it"
      (list
       (loop for x in '(nil 10 nil 20)
             when x collect it)
       (loop for x in '(nil 10 nil 20)
             if x collect it and count t into c else collect :none
             finally (return c))
       (loop for x in '(nil nil 77 88)
             when x return it)
       (loop for x in '(1 2 3 4)
             when (and (evenp x) (* x 10))
               sum it)))

;;; Note: Hash-table (`being the hash-keys/hash-values of`) and package
;;; (`being the symbols/present-symbols/external-symbols of`) LOOP drivers are
;;; implemented in `share/rlisp/ansi/loop.lisp` via `with-hash-table-iterator`
;;; and `with-package-iterator`; runtime execution tests for those drivers belong
;;; with M15 (`hashtables.lisp`) and package iterator runtime support.

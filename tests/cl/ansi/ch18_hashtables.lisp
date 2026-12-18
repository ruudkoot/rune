;;;; ANSI Common Lisp Chapter 18: Hash Tables (M15).
;;;; Differential suite across rlisp (ClInterp, runevm -O0/-O2 --jit=off/all,
;;;; runevm-stack), SBCL, and CLISP.
;;;; Note: may be loaded with share/rlisp/ansi/loop.lisp for LOOP hash-keys tests.

(defun show (label val)
  (write-string label)
  (write-string ": ")
  (let ((*print-pretty* nil))
    (prin1 val))
  (terpri))

(defun norm-ht-test (sym)
  (let ((s (symbol-name sym)))
    (cond
      ((string= s "FASTHASH-EQ") 'eq)
      ((string= s "FASTHASH-EQL") 'eql)
      ((string= s "FASTHASH-EQUAL") 'equal)
      ((string= s "FASTHASH-EQUALP") 'equalp)
      (t sym))))

;;; 1. Constructors, Tests (Symbol & Function Designators), Predicates & Introspection
(show "constructors-and-accessors"
      (let ((h-def (make-hash-table))
            (h-eq (make-hash-table :test #'eq :size 30 :rehash-size 10 :rehash-threshold 0.5d0))
            (h-eql (make-hash-table :test 'eql))
            (h-equal (make-hash-table :test #'equal :rehash-size 2.0d0))
            (h-equalp (make-hash-table :test 'equalp)))
        (list (list (hash-table-p h-def) (hash-table-p nil) (hash-table-p #(1 2)))
              (list (norm-ht-test (hash-table-test h-def))
                    (norm-ht-test (hash-table-test h-eq))
                    (norm-ht-test (hash-table-test h-eql))
                    (norm-ht-test (hash-table-test h-equal))
                    (norm-ht-test (hash-table-test h-equalp)))
              (list (>= (hash-table-size h-eq) 30)
                    (and (numberp (hash-table-rehash-size h-eq))
                         (> (hash-table-rehash-size h-eq) 1))
                    (and (realp (hash-table-rehash-threshold h-eq))
                         (> (hash-table-rehash-threshold h-eq) 0)
                         (<= (hash-table-rehash-threshold h-eq) 1))
                    (= (hash-table-rehash-size h-equal) 2.0d0)
                    (realp (hash-table-rehash-size h-def))
                    (> (hash-table-rehash-size h-def) 1)
                    (realp (hash-table-rehash-threshold h-def))
                    (> (hash-table-rehash-threshold h-def) 0)
                    (<= (hash-table-rehash-threshold h-def) 1)
                    (hash-table-count h-def)))))

;;; 2. GETHASH (2 values & default), (SETF GETHASH), REMHASH, CLRHASH
(show "gethash-setf-rem-clr"
      (let ((ht (make-hash-table :test 'equal)))
        (multiple-value-bind (v0 p0) (gethash "missing" ht)
          (multiple-value-bind (v1 p1) (gethash "missing" ht 'fallback)
            (setf (gethash "a" ht) nil)
            (setf (gethash (list 1 2) ht) 100)
            (setf (gethash (list 3 4) ht) 200)
            (let ((g-nil (multiple-value-list (gethash "a" ht 'fallback)))
                  (g-hit (multiple-value-list (gethash (list 1 2) ht)))
                  (cnt1 (hash-table-count ht))
                  (rem1 (remhash "a" ht))
                  (rem2 (remhash "a" ht))
                  (g-after-rem (multiple-value-list (gethash "a" ht 'gone)))
                  (cnt2 (hash-table-count ht)))
              (let ((clr-ret (clrhash ht)))
                (list (list v0 p0 v1 p1)
                      g-nil g-hit cnt1 rem1 rem2 g-after-rem cnt2
                      (eq clr-ret ht)
                      (hash-table-count ht)
                      (multiple-value-list (gethash (list 1 2) ht)))))))))

;;; 3. EQ, EQL, EQUAL, EQUALP Semantics
(show "equality-modes"
      (let ((h-eq (make-hash-table :test 'eq))
            (h-eql (make-hash-table :test 'eql))
            (h-equal (make-hash-table :test 'equal))
            (h-equalp (make-hash-table :test 'equalp))
            (c1 (list 1 2))
            (c2 (list 1 2)))
        (setf (gethash c1 h-eq) 'c1-val)
        (setf (gethash 'sym h-eq) 'sym-val)
        (setf (gethash 1 h-eql) 'int-1)
        (setf (gethash 1.0d0 h-eql) 'flt-1)
        (setf (gethash #\a h-eql) 'char-a)
        (setf (gethash (list "hello" #*101) h-equal) 'eq-hit)
        (setf (gethash "KeyStr" h-equalp) 'str-hit)
        (setf (gethash 42 h-equalp) 'num-42)
        (setf (gethash (vector 1 'a #\x) h-equalp) 'vec-hit)
        (list (list (nth-value 0 (gethash c1 h-eq))
                    (nth-value 1 (gethash c2 h-eq))
                    (nth-value 0 (gethash 'sym h-eq)))
              (list (nth-value 0 (gethash 1 h-eql))
                    (nth-value 0 (gethash 1.0d0 h-eql))
                    (nth-value 0 (gethash #\a h-eql))
                    (nth-value 1 (gethash #\A h-eql)))
              (list (nth-value 0 (gethash (list "hello" #*101) h-equal))
                    (nth-value 1 (gethash (list "HELLO" #*101) h-equal)))
              (list (nth-value 0 (gethash "keystr" h-equalp))
                    (nth-value 0 (gethash 42.0d0 h-equalp))
                    (nth-value 0 (gethash (list #\k #\e #\y #\s #\t #\r) h-equalp nil))
                    (nth-value 0 (gethash (vector 1.0d0 'a #\X) h-equalp))))))

;;; 4. MAPHASH, WITH-HASH-TABLE-ITERATOR (including nested), LOOP HASH-KEYS/HASH-VALUES
(show "maphash-and-iterators"
      (let ((ht (make-hash-table :test 'equal))
            (pairs-map nil)
            (pairs-iter nil)
            (ht2 (make-hash-table :test 'eq))
            (nested-sum 0))
        (setf (gethash "k3" ht) 30)
        (setf (gethash "k1" ht) 10)
        (setf (gethash "k2" ht) 20)
        (maphash (lambda (k v)
                   (setq pairs-map (cons (cons k v) pairs-map)))
                 ht)
        (with-hash-table-iterator (next-entry ht)
          (tagbody
           lp
             (multiple-value-bind (more k v) (next-entry)
               (when more
                 (setq pairs-iter (cons (cons k v) pairs-iter))
                 (go lp)))))
        (setf (gethash 'x ht2) 100)
        (setf (gethash 'y ht2) 200)
        (with-hash-table-iterator (it1 ht)
          (tagbody
           l1
             (multiple-value-bind (m1 k1 v1) (it1)
               (declare (ignore k1))
               (when m1
                 (with-hash-table-iterator (it2 ht2)
                   (tagbody
                    l2
                      (multiple-value-bind (m2 k2 v2) (it2)
                        (declare (ignore k2))
                        (when m2
                          (setq nested-sum (+ nested-sum (* v1 v2)))
                          (go l2)))))
                 (go l1)))))
        (let ((loop-keys (sort (loop for k being the hash-keys of ht collect k) #'string<))
              (loop-pairs (sort (loop for k being the hash-keys of ht using (hash-value v)
                                      collect (cons k v))
                                #'string< :key #'car))
              (loop-vals (sort (loop for v being the hash-values of ht collect v) #'<)))
          (list (sort pairs-map #'string< :key #'car)
                (sort pairs-iter #'string< :key #'car)
                nested-sum
                loop-keys
                loop-pairs
                loop-vals))))

;;; 5. SXHASH Invariants
(show "sxhash-invariants"
      (let* ((s1 "rune-sxhash")
             (s2 (concatenate 'string "rune-" "sxhash"))
             (l1 (list 1 "ab" #*1010 'sym))
             (l2 (list 1 (concatenate 'string "a" "b") (make-array 4 :element-type 'bit :initial-contents '(1 0 1 0)) 'sym)))
        (list (and (integerp (sxhash s1)) (>= (sxhash s1) 0))
              (= (sxhash s1) (sxhash s2))
              (= (sxhash l1) (sxhash l2))
              (= (sxhash 12345) (sxhash 12345))
              (= (sxhash 'alpha) (sxhash 'alpha))
              (= (sxhash #\Q) (sxhash #\Q)))))

;;; 6. Growth, Rehash, & GC-Stress Test on EQ and EQL Tables (500+ entries)
(show "gc-stress-500"
      (let ((h-eq (make-hash-table :test 'eq :size 8 :rehash-size 2.0d0 :rehash-threshold 0.75d0))
            (h-eql (make-hash-table :test 'eql :size 8 :rehash-size 2 :rehash-threshold 0.8d0))
            (eq-keys nil)
            (eql-keys nil)
            (i 0))
        ;; Insert 540 distinct heap objects (180 conses, 180 vectors, 180 closures) into EQ table,
        ;; plus 300 entries into EQL table, while churning allocations to trigger GCs + rehashes.
        (tagbody
         ins-lp
           (when (< i 180)
             (let ((c (list i 'cons-k))
                   (v (vector i 'vec-k))
                   (fn (let ((captured i)) (lambda () captured))))
               (setf (gethash c h-eq) (* i 3))
               (setf (gethash v h-eq) (+ 1000 (* i 5)))
               (setf (gethash fn h-eq) (+ 5000 i))
               (setq eq-keys (cons (cons c (* i 3)) eq-keys))
               (setq eq-keys (cons (cons v (+ 1000 (* i 5))) eq-keys))
               (setq eq-keys (cons (cons fn (+ 5000 i)) eq-keys)))
             (when (= (mod i 10) 0)
               (let ((junk (make-array 40 :initial-element (list i 'junk))))
                 (aref junk 0)))
             (setq i (1+ i))
             (go ins-lp)))
        (let ((j 0))
          (tagbody
           eql-lp
             (when (< j 300)
               (let ((k (+ 1000 j)))
                 (setf (gethash k h-eql) (- k))
                 (setq eql-keys (cons (cons k (- k)) eql-keys)))
               (when (= (mod j 20) 0)
                 (let ((junk (list j (vector j 'more-junk))))
                   (car junk)))
               (setq j (1+ j))
               (go eql-lp))))
        (let ((eq-ok t)
              (eql-ok t)
              (eq-sum 0)
              (rem-ok t))
          (dolist (p eq-keys)
            (multiple-value-bind (v ok) (gethash (car p) h-eq)
              (unless (and ok (= v (cdr p)))
                (setq eq-ok nil))))
          (dolist (p eql-keys)
            (multiple-value-bind (v ok) (gethash (car p) h-eql)
              (unless (and ok (= v (cdr p)))
                (setq eql-ok nil))))
          (maphash (lambda (k v)
                     (declare (ignore k))
                     (setq eq-sum (+ eq-sum v)))
                   h-eq)
          ;; Delete 100 entries and verify remaining count & lookups
          (let ((k 0))
            (tagbody
             del-lp
               (when (< k 100)
                 (unless (remhash (+ 1000 k) h-eql)
                   (setq rem-ok nil))
                 (setq k (1+ k))
                 (go del-lp))))
          (list eq-ok
                eql-ok
                (hash-table-count h-eq)
                (> (hash-table-size h-eq) 8)
                eq-sum
                rem-ok
                (hash-table-count h-eql)
                (nth-value 1 (gethash 1050 h-eql))
                (nth-value 0 (gethash 1250 h-eql))))))

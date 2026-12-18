;;;; Extensible Sequences Test Suite (--ext=extensible-sequences, M27).
;;;; Differential suite across rlisp (clos.lisp + ext/extensible-sequences.lisp) and SBCL (SB-SEQUENCE).

(in-package "COMMON-LISP-USER")

(defpackage "EXT-SEQ-TEST"
  (:use "COMMON-LISP")
  #+rlisp (:import-from "RLISP-SEQUENCE"
                        "PROTOCOL-UNIMPLEMENTED"
                        "PROTOCOL-UNIMPLEMENTED-OPERATION"
                        "MAKE-SEQUENCE-ITERATOR"
                        "WITH-SEQUENCE-ITERATOR"
                        "WITH-SEQUENCE-ITERATOR-FUNCTIONS"
                        "DOSEQUENCE"
                        "MAKE-SEQUENCE-LIKE"
                        "ADJUST-SEQUENCE"
                        "EMPTYP"
                        "CANONIZE-TEST"
                        "CANONIZE-KEY")
  #+sbcl (:import-from "SB-SEQUENCE"
                       "PROTOCOL-UNIMPLEMENTED"
                       "PROTOCOL-UNIMPLEMENTED-OPERATION"
                       "MAKE-SEQUENCE-ITERATOR"
                       "WITH-SEQUENCE-ITERATOR"
                       "WITH-SEQUENCE-ITERATOR-FUNCTIONS"
                       "DOSEQUENCE"
                       "MAKE-SEQUENCE-LIKE"
                       "ADJUST-SEQUENCE"
                       "EMPTYP"
                       "CANONIZE-TEST"
                       "CANONIZE-KEY"))

(in-package "EXT-SEQ-TEST")

(defun assert-true (label val)
  (unless val
    (write-string "FAIL: ")
    (write-line label)
    (finish-output)
    (error (concatenate 'string "FAIL: " label)))
  (write-string "PASS: ")
  (write-string label)
  (terpri)
  (finish-output))

(defun assert-equal (label got expected)
  (unless (equal got expected)
    (write-string "FAIL: ")
    (write-string label)
    (write-string " got=")
    (write-string (prin1-to-string got))
    (write-string " expected=")
    (write-line (prin1-to-string expected))
    (finish-output)
    (error (concatenate 'string "FAIL: " label
                        " got=" (prin1-to-string got)
                        " expected=" (prin1-to-string expected))))
  (write-string "PASS: ")
  (write-string label)
  (terpri)
  (finish-output))

(defun assert-signals (label thunk)
  (let ((ok nil))
    #+sbcl
    (handler-case (funcall thunk)
      (error () (setq ok t)))
    #+rlisp
    (block err-blk
      (let ((h (lambda (c) (declare (ignore c)) (setq ok t) (return-from err-blk nil))))
        (cl::$handler-bind (list (cons 't h)) thunk)))
    (assert-true label ok)))

;;; ---- 1. Package, Features & Zero ANSI Leakage ----

#+rlisp
(progn
  (assert-true "SEQUENCE nickname matches RLISP-SEQUENCE"
               (eq 'sequence:length 'rlisp-sequence:length))
  (assert-true "EXTENSIBLE-SEQUENCES nickname matches RLISP-SEQUENCE"
               (eq 'extensible-sequences:dosequence 'rlisp-sequence:dosequence))
  (assert-true "TRIVIAL-EXTENSIBLE-SEQUENCES nickname matches RLISP-SEQUENCE"
               (eq 'trivial-extensible-sequences:emptyp 'rlisp-sequence:emptyp))
  (assert-true "RLISP-SEQUENCE:LENGTH is distinct from CL:LENGTH"
               (not (eq 'rlisp-sequence:length 'cl:length)))
  (when (fboundp 'find-package)
    (assert-true "RLISP-SEQUENCE package exists"
                 (funcall (fdefinition 'find-package) "RLISP-SEQUENCE"))
    (assert-true "SEQUENCE nickname exists"
                 (eq (funcall (fdefinition 'find-package) "SEQUENCE")
                     (funcall (fdefinition 'find-package) "RLISP-SEQUENCE")))
    (assert-true "EXTENSIBLE-SEQUENCES nickname exists"
                 (eq (funcall (fdefinition 'find-package) "EXTENSIBLE-SEQUENCES")
                     (funcall (fdefinition 'find-package) "RLISP-SEQUENCE")))
    (assert-true "TRIVIAL-EXTENSIBLE-SEQUENCES nickname exists"
                 (eq (funcall (fdefinition 'find-package) "TRIVIAL-EXTENSIBLE-SEQUENCES")
                     (funcall (fdefinition 'find-package) "RLISP-SEQUENCE"))))
  (assert-true ":EXTENSIBLE-SEQUENCES in *features*" (member :extensible-sequences *features*))
  (assert-true ":RLISP-SEQUENCE in *features*" (member :rlisp-sequence *features*))
  (when (fboundp 'find-symbol)
    (assert-true "MAKE-SEQUENCE-ITERATOR not leaked into COMMON-LISP"
                 (null (funcall (fdefinition 'find-symbol) "MAKE-SEQUENCE-ITERATOR" "COMMON-LISP")))
    (assert-true "DOSEQUENCE not leaked into COMMON-LISP"
                 (null (funcall (fdefinition 'find-symbol) "DOSEQUENCE" "COMMON-LISP")))
    (assert-true "PROTOCOL-UNIMPLEMENTED not leaked into COMMON-LISP"
                 (null (funcall (fdefinition 'find-symbol) "PROTOCOL-UNIMPLEMENTED" "COMMON-LISP")))))

;;; ---- 2. Minimal Iterator-Only Sequence & PROTOCOL-UNIMPLEMENTED ----

(defclass iota-seq (standard-object sequence)
  ((count :initarg :count :reader iota-count)))

(defmethod make-sequence-iterator ((s iota-seq) &key from-end (start 0) end)
  (let* ((n (iota-count s))
         (en (or end n))
         (st (if from-end (1- en) start))
         (lim (if from-end (1- start) en)))
    (values st lim (if from-end t nil)
            (lambda (seq it fe) (declare (ignore seq)) (if fe (1- it) (1+ it)))
            (lambda (seq it l fe) (declare (ignore seq)) (if fe (<= it l) (>= it l)))
            (lambda (seq it) (declare (ignore seq)) (* it 10))
            (lambda (v seq it) (declare (ignore v seq it)) (error "iota-seq is read-only"))
            (lambda (seq it) (declare (ignore seq)) it)
            (lambda (seq it) (declare (ignore seq)) it))))

(let ((io (make-instance 'iota-seq :count 4)))
  (assert-true "typep iota-seq sequence" (typep io 'sequence))
  (assert-true "subtypep iota-seq sequence" (subtypep 'iota-seq 'sequence))
  (assert-equal "find on iterator-only seq" (find 20 io) 20)
  (assert-equal "position on iterator-only seq" (position 20 io) 2)
  (assert-equal "count-if on iterator-only seq" (count-if (lambda (x) (>= x 20)) io) 2)
  (assert-equal "reduce on iterator-only seq" (reduce #'+ io) 60)
  (assert-equal "reduce from-end on iterator-only seq"
                (reduce #'cons io :from-end t :initial-value nil)
                '(0 10 20 30))
  (assert-equal "map list on iterator-only seq" (map 'list #'1+ io) '(1 11 21 31))
  (assert-equal "concatenate list on iterator-only seq"
                (concatenate 'list io '(99))
                '(0 10 20 30 99))
  (assert-equal "coerce to list on iterator-only seq" (coerce io 'list) '(0 10 20 30))
  (assert-true "every on iterator-only seq" (every (lambda (x) (integerp x)) io))
  (assert-true "some on iterator-only seq" (some (lambda (x) (= x 30)) io))
  (assert-true "notevery on iterator-only seq" (notevery #'plusp io))
  (assert-true "notany on iterator-only seq" (notany #'minusp io))
  (let ((acc nil))
    (dosequence (x io) (push x acc))
    (assert-equal "dosequence on iterator-only seq" (nreverse acc) '(0 10 20 30)))
  (assert-signals "length on iterator-only signals protocol-unimplemented"
                  (lambda () (length io)))
  (assert-signals "elt on iterator-only signals protocol-unimplemented"
                  (lambda () (elt io 0))))

;;; ---- 3. Full User Sequence Class (VEC-SEQ) across All Ch 17 Operations ----

(defclass vec-seq (#+rlisp sequence:extensible-sequence
                   #+sbcl standard-object #+sbcl sequence)
  ((data :initarg :data :accessor vec-seq-data)))

(defmethod sequence:length ((s vec-seq))
  (length (vec-seq-data s)))

(defmethod sequence:elt ((s vec-seq) index)
  (aref (vec-seq-data s) index))

(defmethod (setf sequence:elt) (new-value (s vec-seq) index)
  (setf (aref (vec-seq-data s) index) new-value))

(defmethod make-sequence-like ((s vec-seq) len &key (initial-element nil iep) (initial-contents nil icp))
  (declare (ignore s))
  (make-instance 'vec-seq
                 :data (cond
                         (icp
                          (let ((arr (make-array len))
                                (i 0))
                            (dosequence (x initial-contents)
                              (setf (aref arr i) x)
                              (setq i (1+ i)))
                            arr))
                         (iep (make-array len :initial-element initial-element))
                         (t (make-array len)))))

(defmethod adjust-sequence ((s vec-seq) len &key (initial-element nil iep) (initial-contents nil icp))
  (setf (vec-seq-data s)
        (cond
          (icp
           (let ((arr (make-array len))
                 (i 0))
             (dosequence (x initial-contents)
               (setf (aref arr i) x)
               (setq i (1+ i)))
             arr))
          (t
           (let* ((old (vec-seq-data s))
                  (copy-n (min len (length old)))
                  (arr (if iep
                           (make-array len :initial-element initial-element)
                           (make-array len))))
             (dotimes (i copy-n)
               (setf (aref arr i) (aref old i)))
             arr))))
  s)

(defun vs (&rest items)
  (make-instance 'vec-seq :data (apply #'vector items)))

(defun vs-list (s)
  (coerce (vec-seq-data s) 'list))

(let ((s (vs 10 20 30 20 40)))
  (assert-true "not emptyp vec-seq" (not (emptyp s)))
  (assert-true "emptyp empty vec-seq" (emptyp (vs)))
  (assert-equal "length vec-seq" (length s) 5)
  (assert-equal "elt vec-seq" (elt s 2) 30)
  (setf (elt s 2) 35)
  (assert-equal "setf elt vec-seq" (elt s 2) 35)
  (setf (elt s 2) 30)

  ;; subseq, setf subseq, copy-seq
  (assert-equal "subseq vec-seq" (vs-list (subseq s 1 4)) '(20 30 20))
  (let ((s-copy (copy-seq s)))
    (assert-true "copy-seq fresh instance" (not (eq s s-copy)))
    (setf (subseq s-copy 1 3) '(99 88))
    (assert-equal "setf subseq vec-seq" (vs-list s-copy) '(10 99 88 20 40)))

  ;; reverse & nreverse
  (assert-equal "reverse vec-seq" (vs-list (reverse s)) '(40 20 30 20 10))
  (assert-equal "reverse non-destructive" (vs-list s) '(10 20 30 20 40))
  (let ((nr (copy-seq s)))
    (assert-true "nreverse returns same instance" (eq (nreverse nr) nr))
    (assert-equal "nreverse result" (vs-list nr) '(40 20 30 20 10)))

  ;; fill & replace (including self-overlap)
  (let ((f1 (copy-seq s)))
    (fill f1 7 :start 1 :end 4)
    (assert-equal "fill vec-seq" (vs-list f1) '(10 7 7 7 40))
    (replace f1 f1 :start1 0 :end1 3 :start2 2 :end2 5)
    (assert-equal "replace self-overlap vec-seq" (vs-list f1) '(7 7 40 7 40))
    (replace f1 '(1 2) :start1 3)
    (assert-equal "replace from list into vec-seq" (vs-list f1) '(7 7 40 1 2)))

  ;; count / find / position
  (assert-equal "count vec-seq" (count 20 s) 2)
  (assert-equal "count-if vec-seq" (count-if #'evenp s :start 1 :end 4) 3)
  (assert-equal "count-if-not vec-seq" (count-if-not (lambda (x) (= x 20)) s) 3)
  (assert-equal "find vec-seq" (find 30 s) 30)
  (assert-equal "find-if vec-seq" (find-if (lambda (x) (> x 15)) s :from-end t) 40)
  (assert-equal "find-if-not vec-seq" (find-if-not (lambda (x) (< x 25)) s) 30)
  (assert-equal "position vec-seq" (position 20 s) 1)
  (assert-equal "position from-end vec-seq" (position 20 s :from-end t) 3)
  (assert-equal "position-if vec-seq" (position-if (lambda (x) (> x 25)) s) 2)
  (assert-equal "position-if-not vec-seq" (position-if-not (lambda (x) (< x 35)) s) 4)

  ;; substitute / nsubstitute
  (assert-equal "substitute vec-seq"
                (vs-list (substitute 99 20 s :from-end t :count 1))
                '(10 20 30 99 40))
  (let ((ns (copy-seq s)))
    (nsubstitute-if 0 (lambda (x) (>= x 30)) ns)
    (assert-equal "nsubstitute-if vec-seq" (vs-list ns) '(10 20 0 20 0)))

  ;; remove / delete / remove-duplicates / delete-duplicates
  (assert-equal "remove vec-seq" (vs-list (remove 20 s)) '(10 30 40))
  (assert-equal "remove from-end count 1" (vs-list (remove 20 s :from-end t :count 1)) '(10 20 30 40))
  (assert-equal "remove-if vec-seq" (vs-list (remove-if (lambda (x) (> x 25)) s)) '(10 20 20))
  (assert-equal "remove-duplicates vec-seq" (vs-list (remove-duplicates s)) '(10 30 20 40))
  (assert-equal "remove-duplicates from-end vec-seq"
                (vs-list (remove-duplicates s :from-end t))
                '(10 20 30 40))
  (let ((ds (copy-seq s)))
    (assert-true "delete returns adjusted seq" (eq (delete 20 ds) ds))
    (assert-equal "delete result" (vs-list ds) '(10 30 40)))
  (let ((dd (copy-seq s)))
    (delete-duplicates dd :from-end t)
    (assert-equal "delete-duplicates result" (vs-list dd) '(10 20 30 40)))

  ;; sort & stable-sort
  (let ((st (vs '(2 . a) '(1 . x) '(2 . b) '(1 . y))))
    (stable-sort st #'< :key #'car)
    (assert-equal "stable-sort preserves relative order"
                  (vs-list st)
                  '((1 . x) (1 . y) (2 . a) (2 . b))))
  (let ((so (vs 5 3 1 4 2)))
    (sort so #'<)
    (assert-equal "sort vec-seq" (vs-list so) '(1 2 3 4 5)))

  ;; map, map-into, concatenate, merge, make-sequence, coerce
  (assert-equal "map vec-seq -> vec-seq"
                (vs-list (map 'vec-seq #'+ s (vs 1 2 3 4 5)))
                '(11 22 33 24 45))
  (assert-equal "map vec-seq -> list"
                (map 'list #'1+ (vs 1 2 3))
                '(2 3 4))
  (let ((dst (vs 0 0 0 0)))
    (map-into dst #'* (vs 2 3 4) '(10 10 10))
    (assert-equal "map-into vec-seq" (vs-list dst) '(20 30 40 0)))
  (assert-equal "concatenate vec-seq"
                (vs-list (concatenate 'vec-seq '(1 2) (vs 3 4) #(5)))
                '(1 2 3 4 5))
  (assert-equal "merge vec-seq"
                (vs-list (merge 'vec-seq (list 1 4 6) (vs 2 3 5) #'<))
                '(1 2 3 4 5 6))
  (assert-equal "make-sequence vec-seq"
                (vs-list (make-sequence 'vec-seq 3 :initial-element :ok))
                '(:ok :ok :ok))
  (assert-equal "coerce list -> vec-seq"
                (vs-list (coerce '(a b c) 'vec-seq))
                '(a b c))
  (assert-equal "coerce vec-seq -> vector"
                (coerce (coerce (vs 7 8 9) 'vector) 'list)
                '(7 8 9))

  ;; search & mismatch
  (assert-equal "search vec-seq in vec-seq" (search (vs 20 30) s) 1)
  (assert-equal "search list in vec-seq from-end" (search '(20) s :from-end t) 3)
  (assert-equal "mismatch vec-seq vs list" (mismatch s '(10 20 99 20 40)) 2)
  (assert-equal "mismatch vec-seq from-end" (mismatch s '(10 99 30 20 40) :from-end t) 2))

;;; ---- 4. RLISP-SEQUENCE Protocol Directly on Built-In Lists & Vectors ----

(let ((lst (list 1 2 3 4))
      (vec (vector 10 20 30)))
  (assert-equal "sequence:length on list" (sequence:length lst) 4)
  (assert-equal "sequence:length on vector" (sequence:length vec) 3)
  (assert-equal "sequence:elt on list" (sequence:elt lst 2) 3)
  (assert-equal "sequence:elt on vector" (sequence:elt vec 1) 20)
  (setf (sequence:elt lst 1) 22)
  (assert-equal "(setf sequence:elt) on list" lst '(1 22 3 4))
  (assert-equal "sequence:find on vector" (sequence:find 20 vec) 20)
  (assert-equal "sequence:reduce on list" (sequence:reduce #'+ lst) 30)
  (assert-equal "sequence:make-sequence-like on string"
                (make-sequence-like "ab" 3 :initial-element #\z)
                "zzz")
  (assert-equal "sequence:adjust-sequence on vector"
                (coerce (adjust-sequence #(1 2) 4 :initial-element 9) 'list)
                '(1 2 9 9))
  (assert-equal "sequence:map on nil prototype"
                (sequence:map nil #'1+ #(1 2 3))
                '(2 3 4))
  (assert-equal "sequence:concatenate on string prototype"
                (sequence:concatenate "" '(#\a #\b) "cd")
                "abcd")
  (with-sequence-iterator-functions (it-step it-endp it-elt it-setelt it-idx it-copy) (vec)
    (declare (ignore it-setelt it-copy))
    (let ((sum 0) (last-idx -1))
      (tagbody
       lp
         (unless (it-endp)
           (setq sum (+ sum (it-elt)))
           (setq last-idx (it-idx))
           (it-step)
           (go lp)))
      (assert-equal "with-sequence-iterator-functions sum" sum 60)
      (assert-equal "with-sequence-iterator-functions last-idx" last-idx 2))))

;;; ---- 5. Custom Operation Specialization (Overriding SEQUENCE:FIND) ----

(defvar *custom-find-called* nil)

(defclass indexed-seq (vec-seq) ())

(defmethod sequence:find (item (s indexed-seq) &key from-end test test-not start end key)
  (declare (ignore from-end test test-not start end key))
  (setq *custom-find-called* t)
  (call-next-method))

(let ((is (make-instance 'indexed-seq :data #(100 200 300))))
  (setq *custom-find-called* nil)
  (assert-equal "cl:find dispatches custom sequence:find" (find 200 is) 200)
  (assert-true "custom sequence:find method was invoked" *custom-find-called*))

(write-line "ALL_EXTENSIBLE_SEQUENCES_PASS")

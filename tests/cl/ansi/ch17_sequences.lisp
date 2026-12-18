;;;; ANSI Common Lisp Chapter 17: Generic Sequences (M15).
;;;; Differential suite across rlisp (ClInterp, runevm -O0/-O2 --jit=off/all,
;;;; runevm-stack), SBCL, and CLISP.

(defun show (label val)
  (write-string label)
  (write-string ": ")
  (let ((*print-pretty* nil))
    (prin1 val))
  (terpri))

(defun seq->list (s)
  (let ((n (length s))
        (acc nil)
        (i 0))
    (tagbody
     lp
       (when (< i n)
         (setq acc (cons (elt s i) acc))
         (setq i (1+ i))
         (go lp)))
    (nreverse acc)))

;;; 1. LENGTH, ELT, (SETF ELT), COPY-SEQ, SUBSEQ, (SETF SUBSEQ)
(show "length-and-elt"
      (let ((lst (list 'a 'b 'c 'd))
            (vec (vector 10 20 30))
            (fp (make-array 5 :fill-pointer 2 :initial-contents '(100 200 300 400 500)))
            (str "hello")
            (bv (make-array 4 :element-type 'bit :fill-pointer 3 :initial-contents '(1 0 1 1))))
        (setf (elt lst 2) 'cc)
        (funcall #'(setf elt) 999 fp 1)
        (list (list (length nil) (length lst) (length vec) (length fp) (length str) (length bv))
              (elt lst 2)
              (elt fp 1)
              (elt str 4)
              (elt bv 2))))

(show "copy-subseq-setf"
      (let* ((v (make-array 6 :fill-pointer 5 :initial-contents '(1 2 3 4 5 99)))
             (cp (copy-seq v))
             (l (list 'a 'b 'c 'd 'e))
             (s1 (subseq l 1 4))
             (s2 (subseq v 2)))
        (setf (elt cp 0) 111)
        (setf (subseq l 1 4) '(x y))
        (setf (subseq v 1 4) (subseq v 0 3))
        (list (eq cp v)
              (elt v 0)
              (elt cp 0)
              s1
              (seq->list s2)
              l
              (seq->list v))))

;;; 2. REVERSE, NREVERSE, MAKE-SEQUENCE, CONCATENATE
(show "reverse-make-concat"
      (let* ((l1 (list 1 2 3))
             (v1 (vector 'a 'b 'c 'd))
             (fp (make-array 5 :fill-pointer 3 :initial-contents '(7 8 9 0 0)))
             (bv #*1101)
             (s1 (make-sequence 'list 4 :initial-element 'z))
             (s2 (make-sequence 'vector 3 :initial-element 5))
             (s3 (make-sequence 'bit-vector 4 :initial-element 1))
             (s4 (make-sequence 'string 3 :initial-element #\k))
             (s5 (make-sequence '(vector * 3) 3 :initial-element 'q))
             (cl (concatenate 'list l1 fp '(99)))
             (cv (concatenate 'vector '(1 2) v1))
             (cs (concatenate 'string "ab" '(#\c #\d) "ef"))
             (cb (concatenate 'bit-vector #*10 '(0 1))))
        (list (reverse l1)
              (nreverse (copy-list l1))
              (seq->list (reverse fp))
              (seq->list (nreverse (copy-seq fp)))
              (seq->list (reverse bv))
              s1
              (list (vectorp s2) (seq->list s2))
              (list (bit-vector-p s3) (seq->list s3))
              (list (stringp s4) (seq->list s4))
              (seq->list s5)
              cl
              (list (vectorp cv) (seq->list cv))
              (list (stringp cs) (seq->list cs))
              (list (bit-vector-p cb) (seq->list cb)))))

;;; 3. MAP & MAP-INTO
(show "map-and-map-into"
      (let* ((acc nil)
             (m-nil (map nil (lambda (x y) (setq acc (cons (+ x y) acc)))
                         '(1 2 3 4)
                         (vector 10 20 30)))
             (m-list (map 'list #'* '(2 3 4) '(5 6 7 8)))
             (m-vec (map 'vector #'+ (make-array 4 :fill-pointer 2 :initial-contents '(1 2 9 9)) '(10 20 30)))
             (m-str (map 'string (lambda (c) (if (char= c #\a) #\A c)) '(#\b #\a #\n #\a)))
             (m-bit (map 'bit-vector (lambda (a b) (if (= a b) 1 0)) #*1100 #*1010))
             (fp-dst (make-array 6 :fill-pointer 6 :initial-element 0)))
        (map-into fp-dst #'+ '(1 2 3) #(10 20 30 40))
        (let ((res-fp (fill-pointer fp-dst))
              (res-elems (seq->list fp-dst))
              (lst-dst (list 0 0 0 0)))
          (map-into lst-dst #'1+ '(10 20))
          (list m-nil (nreverse acc) m-list (seq->list m-vec)
                (list (stringp m-str) (seq->list m-str))
                (list (bit-vector-p m-bit) (seq->list m-bit))
                res-fp res-elems lst-dst))))

;;; 4. REDUCE
(show "reduce"
      (list (reduce #'+ '(1 2 3 4))
            (reduce #'- '(1 2 3 4))
            (reduce #'- '(1 2 3 4) :from-end t)
            (reduce #'- '(1 2 3 4) :initial-value 100)
            (reduce #'- '(1 2 3 4) :from-end t :initial-value 100)
            (reduce #'list '(1 2 3 4) :from-end t :initial-value 'end)
            (reduce #'+ '(10 20 30 40 50) :start 1 :end 4)
            (reduce #'+ '())
            (reduce #'+ '() :initial-value 42)
            (reduce #'+ '(7))
            (reduce #'- '(7) :from-end t)
            (reduce #'+ '((1 a) (2 b) (3 c)) :key #'car)))

;;; 5. COUNT / FIND / POSITION (+ -IF / -IF-NOT, :FROM-END, :KEY, :TEST, :TEST-NOT, :START/:END)
(show "count-find-position"
      (let ((xs '((a 1) (b 2) (a 3) (c 2) (a 4)))
            (v (vector 10 20 30 20 40))
            (fp (make-array 5 :fill-pointer 3 :initial-contents '(1 2 3 2 1))))
        (list (count 'a xs :key #'car)
              (count 'a xs :key #'car :start 1 :end 4)
              (count-if #'evenp v)
              (count-if-not #'evenp '(1 2 3 4 5))
              (count 1 fp)
              (find 2 xs :key #'cadr)
              (find 2 xs :key #'cadr :from-end t)
              (find-if (lambda (x) (> x 15)) v)
              (find-if (lambda (x) (> x 15)) v :from-end t)
              (find-if-not #'oddp '(1 3 4 5 6) :from-end t)
              (position 20 v)
              (position 20 v :from-end t)
              (position 20 v :start 2 :end 5)
              (position-if #'evenp '(1 3 5 6 8 9))
              (position-if-not #'evenp '(2 4 5 7 8) :from-end t)
              (position "B" '("a" "b" "c") :test #'string-equal)
              (position 'x '(x x y x) :test-not #'eq))))

;;; 6. SEARCH & MISMATCH
(show "search-and-mismatch"
      (list (search '(2 3) '(1 2 3 2 3 4))
            (search '(2 3) '(1 2 3 2 3 4) :from-end t)
            (search '() '(1 2 3))
            (search '() '(1 2 3) :from-end t)
            (search '(2 3) '(1 2 3 2 3 4) :start2 2 :end2 5)
            (search '("b" "C") '("A" "B" "c" "d") :test #'string-equal)
            (mismatch '(1 2 3) '(1 2 3))
            (mismatch '(1 2 3) '(1 2 9 4))
            (mismatch '(1 2 3) '(1 2))
            (mismatch '(1 2) '(1 2 3))
            (mismatch '(1 2 3 4) '(9 2 3 4) :from-end t)
            (mismatch '(1 2 3 4) '(1 9 3 4) :from-end t)
            (mismatch '(2 3 4) '(1 2 3 4) :from-end t)
            (mismatch '(1 2 3 4) '(2 3 4) :from-end t)
            (mismatch "abc" "aXc" :test #'char-equal)
            (mismatch '((a 1) (b 2)) '((a 1) (c 3)) :key #'car)))

;;; 7. REPLACE, FILL, SUBSTITUTE* / NSUBSTITUTE*
(show "replace-fill-substitute"
      (let ((v1 (vector 'a 'b 'c 'd 'e))
            (v2 (vector 1 2 3 4 5))
            (fp (make-array 5 :fill-pointer 3 :initial-contents '(1 2 3 9 9))))
        (replace v1 v1 :start1 1 :start2 0 :end2 3)
        (replace v2 v2 :start1 0 :start2 2)
        (fill fp 'z :start 1)
        (let ((s1 (substitute 99 2 '(1 2 3 2 4 2 5) :count 2))
              (s2 (substitute 99 2 '(1 2 3 2 4 2 5) :count 2 :from-end t))
              (s3 (substitute-if 0 #'evenp #(1 2 3 4 5 6) :start 1 :end 5))
              (s4 (substitute-if-not 'x (lambda (z) (numberp z)) (list 1 'a 2 'b)))
              (ns (list 1 2 3 2 1)))
          (nsubstitute 88 2 ns :count 1 :from-end t)
          (list (seq->list v1)
                (seq->list v2)
                (seq->list fp)
                (aref fp 3)
                s1 s2 (seq->list s3) s4 ns))))

;;; 8. REMOVE* / DELETE* / REMOVE-DUPLICATES / DELETE-DUPLICATES
(show "remove-delete-dups"
      (let* ((fp-del (make-array 5 :fill-pointer 5 :initial-contents '(1 2 3 2 4)))
             (fp-res (delete 2 fp-del))
             (dl (list 1 2 3 2 4 2 5))
             (dl-res (delete 2 dl :count 2 :from-end t)))
        (list (remove 2 '(1 2 3 2 4 2) :count 2)
              (remove 2 '(1 2 3 2 4 2) :count 2 :from-end t)
              (remove-if #'evenp '(1 2 3 4 5 6) :start 1 :end 5)
              (remove-if-not #'oddp #(1 2 3 4 5))
              (list (fill-pointer fp-res) (seq->list fp-res))
              dl-res
              (remove-duplicates '(1 2 3 2 1 4 3))
              (remove-duplicates '(1 2 3 2 1 4 3) :from-end t)
              (seq->list (remove-duplicates (vector 'a 'b 'a 'c 'b) :start 1 :end 5))
              (delete-duplicates (list 'x 'y 'x 'z 'y) :from-end t))))

;;; 9. SORT, STABLE-SORT, MERGE
(show "sort-stable-merge"
      (let* ((pairs1 (list (cons 2 'a) (cons 1 'b) (cons 2 'c) (cons 1 'd) (cons 2 'e) (cons 0 'f)))
             (pairs2 (vector (cons 2 'a) (cons 1 'b) (cons 2 'c) (cons 1 'd) (cons 2 'e)))
             (s-l (stable-sort (copy-list pairs1) #'< :key #'car))
             (s-v (stable-sort (copy-seq pairs2) #'< :key #'car))
             (u-l (sort (list 5 1 4 2 8 3 7 6) #'<))
             (u-v (sort (make-array 5 :fill-pointer 4 :initial-contents '(40 10 30 20 999)) #'<))
             (m-l (merge 'list (list (cons 1 'a) (cons 3 'b)) (list (cons 1 'c) (cons 2 'd)) #'< :key #'car))
             (m-v (merge 'vector (vector 1 4 7) (list 2 3 8) #'<)))
        (list s-l
              (seq->list s-v)
              u-l
              (list (fill-pointer u-v) (seq->list u-v) (aref u-v 4))
              m-l
              (seq->list m-v))))

;;; 10. Quantifiers: EVERY, SOME, NOTEVERY, NOTANY
(show "quantifiers"
      (list (every #'evenp '(2 4 6))
            (every #'evenp '(2 3 6))
            (every #'< '(1 2 3) #(2 3 4 99))
            (every #'< '(1 2 3) #(2 2 4))
            (every #'evenp '())
            (some #'evenp '(1 3 4 5))
            (some #'evenp '(1 3 5))
            (some (lambda (a b) (and (> a b) (+ a b))) '(1 5 2) '(2 3 4))
            (some #'evenp '())
            (notevery #'evenp '(2 4 6))
            (notevery #'evenp '(2 5 6))
            (notany #'evenp '(1 3 5))
            (notany #'evenp '(1 4 5))))

;;; 11. DELETE-IF, DELETE-IF-NOT, NSUBSTITUTE, NSUBSTITUTE-IF, NSUBSTITUTE-IF-NOT
(show "delete-nsubstitute-if"
      (list (delete-if #'evenp (list 1 2 3 4 5 6))
            (delete-if-not #'oddp (list 1 2 3 4 5 6))
            (seq->list (delete-if #'minusp (vector 1 -2 3 -4 5)))
            (nsubstitute 99 2 (list 1 2 3 2 4) :count 1 :from-end t)
            (nsubstitute-if 0 #'evenp (list 1 2 3 4 5))
            (nsubstitute-if-not 0 #'oddp (list 1 2 3 4 5))))

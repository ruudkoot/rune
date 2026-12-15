;;;; ANSI Common Lisp Chapter 16: Strings (M14).
;;;; Loaded after chars.lisp.

(in-package "COMMON-LISP")

(declaim (notinline string= string-equal string-upcase string-downcase))

(defun stringp (object) (stringp object))

(defun simple-string-p (object)
  (and (stringp object)
       (not (array-has-fill-pointer-p-fallback object))))

;; Helper until arrays.lisp (M15) defines array-has-fill-pointer-p / adjustable-array-p
(defun array-has-fill-pointer-p-fallback (obj)
  (declare (ignore obj))
  nil)

(defun char (string index) (char string index))
(defun schar (string index) (schar string index))

(defun make-string (size &key (initial-element #\Space) (element-type 'character))
  (declare (ignore element-type))
  (unless (and (integerp size) (>= size 0))
    (error "make-string: size must be a non-negative integer"))
  (unless (characterp initial-element)
    (error "make-string: :initial-element must be a character"))
  (make-string size initial-element))

(defun %str-cl-p (x)
  (or (stringp x)
      (and (vectorp x)
           (= (length x) 8)
           (eq (svref x 0) '%cl-array)
           (= (length (svref x 2)) 1)
           (eq (svref x 3) 'character))))

(defun %str-cl-len (str)
  (if (stringp str)
      (length str)
      (if (and (vectorp str)
               (= (length str) 8)
               (eq (svref str 0) '%cl-array))
          (if (svref str 5)
              (car (svref str 5))
              (car (svref str 2)))
          (length str))))

(defun string (x)
  (cond ((%str-cl-p x) x)
        ((symbolp x) (symbol-name x))
        ((characterp x) (make-string 1 x))
        (t (error "string: cannot coerce to string"))))

;;; ---- Substring Bounds Validation ----

(defun %string-bounds (str start end)
  (let* ((len (%str-cl-len str))
         (e (if end end len)))
    (when (or (< start 0) (> e len) (> start e))
      (error "string: invalid :start/:end bounds"))
    (values start e len)))

;;; ---- Case Conversion (STRING-UPCASE, STRING-DOWNCASE, STRING-CAPITALIZE & destructive) ----

(defun %copy-string (str)
  (let* ((len (%str-cl-len str))
         (out (make-string len))
         (i 0))
    (tagbody
     lp
       (when (< i len)
         (setf (char out i) (char str i))
         (setq i (1+ i))
         (go lp)))
    out))

(defun nstring-upcase (string &key (start 0) end)
  (unless (%str-cl-p string)
    (error "nstring-upcase: expected string"))
  (multiple-value-bind (s e len) (%string-bounds string start end)
    (declare (ignore len))
    (let ((i s))
      (tagbody
       lp
         (when (< i e)
           (setf (char string i) (char-upcase (char string i)))
           (setq i (1+ i))
           (go lp)))))
  string)

(defun string-upcase (string &key (start 0) end)
  (let ((copy (%copy-string (string string))))
    (nstring-upcase copy :start start :end end)))

(defun nstring-downcase (string &key (start 0) end)
  (unless (%str-cl-p string)
    (error "nstring-downcase: expected string"))
  (multiple-value-bind (s e len) (%string-bounds string start end)
    (declare (ignore len))
    (let ((i s))
      (tagbody
       lp
         (when (< i e)
           (setf (char string i) (char-downcase (char string i)))
           (setq i (1+ i))
           (go lp)))))
  string)

(defun string-downcase (string &key (start 0) end)
  (let ((copy (%copy-string (string string))))
    (nstring-downcase copy :start start :end end)))

(defun nstring-capitalize (string &key (start 0) end)
  (unless (%str-cl-p string)
    (error "nstring-capitalize: expected string"))
  (multiple-value-bind (s e len) (%string-bounds string start end)
    (declare (ignore len))
    (let ((i s)
          (in-word nil))
      (tagbody
       lp
         (when (< i e)
           (let ((c (char string i)))
             (if (alphanumericp c)
                 (progn
                   (setf (char string i)
                         (if in-word (char-downcase c) (char-upcase c)))
                   (setq in-word t))
                 (setq in-word nil)))
           (setq i (1+ i))
           (go lp)))))
  string)

(defun string-capitalize (string &key (start 0) end)
  (let ((copy (%copy-string (string string))))
    (nstring-capitalize copy :start start :end end)))

;;; ---- Trimming (STRING-TRIM, STRING-LEFT-TRIM, STRING-RIGHT-TRIM) ----

(defun %char-in-bag-p (ch bag)
  (cond
    ((null bag) nil)
    ((consp bag)
     (let ((cur bag) (found nil))
       (tagbody
        lp
          (when (consp cur)
            (if (char= ch (car cur))
                (setq found t)
                (progn (setq cur (cdr cur)) (go lp)))))
       found))
    ((stringp bag)
     (let ((n (length bag)) (i 0) (found nil))
       (tagbody
        lp
          (when (and (not found) (< i n))
            (if (char= ch (char bag i))
                (setq found t)
                (progn (setq i (1+ i)) (go lp)))))
       found))
    ((vectorp bag)
     (let ((n (length bag)) (i 0) (found nil))
       (tagbody
        lp
          (when (and (not found) (< i n))
            (if (char= ch (svref bag i))
                (setq found t)
                (progn (setq i (1+ i)) (go lp)))))
       found))
    (t (error "string-trim: character-bag must be a sequence"))))

(defun %slice-string (str s e)
  (let* ((n (- e s))
         (out (make-string n))
         (i 0))
    (tagbody
     lp
       (when (< i n)
         (setf (char out i) (char str (+ s i)))
         (setq i (1+ i))
         (go lp)))
    out))

(defun string-left-trim (character-bag string)
  (let* ((str (string string))
         (len (length str))
         (i 0))
    (tagbody
     lp
       (when (and (< i len) (%char-in-bag-p (char str i) character-bag))
         (setq i (1+ i))
         (go lp)))
    (%slice-string str i len)))

(defun string-right-trim (character-bag string)
  (let* ((str (string string))
         (len (length str))
         (j len))
    (tagbody
     lp
       (when (and (> j 0) (%char-in-bag-p (char str (1- j)) character-bag))
         (setq j (1- j))
         (go lp)))
    (%slice-string str 0 j)))

(defun string-trim (character-bag string)
  (let* ((str (string string))
         (len (length str))
         (i 0)
         (j len))
    (tagbody
     lp1
       (when (and (< i len) (%char-in-bag-p (char str i) character-bag))
         (setq i (1+ i))
         (go lp1))
     lp2
       (when (and (> j i) (%char-in-bag-p (char str (1- j)) character-bag))
         (setq j (1- j))
         (go lp2)))
    (%slice-string str i j)))

;;; ---- String Comparisons (Case-Sensitive & Case-Insensitive) ----

(defun %string-compare-core (str1 str2 start1 end1 start2 end2 ci-p)
  ;; Returns (values mismatch-idx-in-str1 rel-order) where rel-order is -1, 0, or 1.
  (let* ((a (string str1))
         (b (string str2)))
    (multiple-value-bind (s1 e1 _l1) (%string-bounds a start1 end1)
      (declare (ignore _l1))
      (multiple-value-bind (s2 e2 _l2) (%string-bounds b start2 end2)
        (declare (ignore _l2))
        (let ((i1 s1)
              (i2 s2)
              (ord 0))
          (tagbody
           lp
             (cond
               ((and (= i1 e1) (= i2 e2))
                (setq ord 0))
               ((= i1 e1)
                (setq ord -1))
               ((= i2 e2)
                (setq ord 1))
               (t
                (let* ((c1 (char a i1))
                       (c2 (char b i2))
                       (k1 (if ci-p (%char-fold-code c1) (char-code c1)))
                       (k2 (if ci-p (%char-fold-code c2) (char-code c2))))
                  (cond
                    ((< k1 k2) (setq ord -1))
                    ((> k1 k2) (setq ord 1))
                    (t
                     (setq i1 (1+ i1))
                     (setq i2 (1+ i2))
                     (go lp)))))))
          (values i1 ord))))))

(defun string= (string1 string2 &key (start1 0) end1 (start2 0) end2)
  (multiple-value-bind (_idx ord)
      (%string-compare-core string1 string2 start1 end1 start2 end2 nil)
    (declare (ignore _idx))
    (= ord 0)))

(defun string/= (string1 string2 &key (start1 0) end1 (start2 0) end2)
  (multiple-value-bind (idx ord)
      (%string-compare-core string1 string2 start1 end1 start2 end2 nil)
    (if (/= ord 0) idx nil)))

(defun string< (string1 string2 &key (start1 0) end1 (start2 0) end2)
  (multiple-value-bind (idx ord)
      (%string-compare-core string1 string2 start1 end1 start2 end2 nil)
    (if (< ord 0) idx nil)))

(defun string> (string1 string2 &key (start1 0) end1 (start2 0) end2)
  (multiple-value-bind (idx ord)
      (%string-compare-core string1 string2 start1 end1 start2 end2 nil)
    (if (> ord 0) idx nil)))

(defun string<= (string1 string2 &key (start1 0) end1 (start2 0) end2)
  (multiple-value-bind (idx ord)
      (%string-compare-core string1 string2 start1 end1 start2 end2 nil)
    (if (<= ord 0) idx nil)))

(defun string>= (string1 string2 &key (start1 0) end1 (start2 0) end2)
  (multiple-value-bind (idx ord)
      (%string-compare-core string1 string2 start1 end1 start2 end2 nil)
    (if (>= ord 0) idx nil)))

(defun string-equal (string1 string2 &key (start1 0) end1 (start2 0) end2)
  (multiple-value-bind (_idx ord)
      (%string-compare-core string1 string2 start1 end1 start2 end2 t)
    (declare (ignore _idx))
    (= ord 0)))

(defun string-not-equal (string1 string2 &key (start1 0) end1 (start2 0) end2)
  (multiple-value-bind (idx ord)
      (%string-compare-core string1 string2 start1 end1 start2 end2 t)
    (if (/= ord 0) idx nil)))

(defun string-lessp (string1 string2 &key (start1 0) end1 (start2 0) end2)
  (multiple-value-bind (idx ord)
      (%string-compare-core string1 string2 start1 end1 start2 end2 t)
    (if (< ord 0) idx nil)))

(defun string-greaterp (string1 string2 &key (start1 0) end1 (start2 0) end2)
  (multiple-value-bind (idx ord)
      (%string-compare-core string1 string2 start1 end1 start2 end2 t)
    (if (> ord 0) idx nil)))

(defun string-not-greaterp (string1 string2 &key (start1 0) end1 (start2 0) end2)
  (multiple-value-bind (idx ord)
      (%string-compare-core string1 string2 start1 end1 start2 end2 t)
    (if (<= ord 0) idx nil)))

(defun string-not-lessp (string1 string2 &key (start1 0) end1 (start2 0) end2)
  (multiple-value-bind (idx ord)
      (%string-compare-core string1 string2 start1 end1 start2 end2 t)
    (if (>= ord 0) idx nil)))

;;; Register Chapter 16 functions in *%fdef-alist*
(setq *%fdef-alist*
      (list* (cons 'string #'string)
             (cons 'make-string #'make-string)
             (cons 'stringp #'stringp)
             (cons 'simple-string-p #'simple-string-p)
             (cons 'char #'char)
             (cons 'schar #'schar)
             (cons 'string-upcase #'string-upcase)
             (cons 'string-downcase #'string-downcase)
             (cons 'string-capitalize #'string-capitalize)
             (cons 'nstring-upcase #'nstring-upcase)
             (cons 'nstring-downcase #'nstring-downcase)
             (cons 'nstring-capitalize #'nstring-capitalize)
             (cons 'string-trim #'string-trim)
             (cons 'string-left-trim #'string-left-trim)
             (cons 'string-right-trim #'string-right-trim)
             (cons 'string= #'string=)
             (cons 'string/= #'string/=)
             (cons 'string< #'string<)
             (cons 'string> #'string>)
             (cons 'string<= #'string<=)
             (cons 'string>= #'string>=)
             (cons 'string-equal #'string-equal)
             (cons 'string-not-equal #'string-not-equal)
             (cons 'string-lessp #'string-lessp)
             (cons 'string-greaterp #'string-greaterp)
             (cons 'string-not-greaterp #'string-not-greaterp)
             (cons 'string-not-lessp #'string-not-lessp)
             *%fdef-alist*))

(in-package "COMMON-LISP-USER")

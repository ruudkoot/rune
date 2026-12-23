;;;; ANSI Common Lisp Chapter 13: Characters (M14).
;;;; Loaded after numbers.lisp.

(in-package "COMMON-LISP")

(defconstant char-code-limit #x110000)

(defun char-code (character) (char-code character))
(defun code-char (code) (code-char code))

(defun char-int (character)
  (char-code character))

(defun character (character)
  (cond
    ((characterp character) character)
    ((and (stringp character) (= (length character) 1))
     (char character 0))
    ((and (symbolp character) (= (length (symbol-name character)) 1))
     (char (symbol-name character) 0))
    (t (error 'type-error
              :datum character
              :expected-type '(or character (string 1) symbol)))))

;;; ---- Character Classification Predicates ----

(defun standard-char-p (character)
  (standard-char-p character))

(defun graphic-char-p (character)
  (graphic-char-p character))

(defun upper-case-p (character)
  (upper-case-p character))

(defun lower-case-p (character)
  (lower-case-p character))

(defun both-case-p (character)
  (both-case-p character))

(defun alpha-char-p (character)
  (alpha-char-p character))

(defun digit-char-p (char &optional (radix 10))
  (unless (characterp char)
    (error 'type-error :datum char :expected-type 'character))
  (unless (and (integerp radix) (>= radix 2) (<= radix 36))
    (error 'type-error :datum radix :expected-type '(integer 2 36)))
  (let* ((c (char-code char))
         (d (cond ((and (>= c 48) (<= c 57)) (- c 48))
                  ((and (>= c 65) (<= c 90)) (+ 10 (- c 65)))
                  ((and (>= c 97) (<= c 122)) (+ 10 (- c 97)))
                  (t nil))))
    (if (and d (< d radix)) d nil)))

(defun digit-char (weight &optional (radix 10))
  (unless (and (integerp weight) (>= weight 0))
    (error 'type-error :datum weight :expected-type '(integer 0 *)))
  (unless (and (integerp radix) (>= radix 2) (<= radix 36))
    (error 'type-error :datum radix :expected-type '(integer 2 36)))
  (if (< weight radix)
      (code-char (if (< weight 10) (+ 48 weight) (+ 65 (- weight 10))))
      nil))

(defun alphanumericp (character)
  (alphanumericp character))

;;; ---- Character Case Conversion ----

(defun char-upcase (character)
  (char-upcase character))

(defun char-downcase (character)
  (char-downcase character))

;;; ---- Character Comparisons (Case-Sensitive & Case-Insensitive) ----

(defun %require-char-list (xs)
  (dolist (x xs)
    (unless (characterp x)
      (error 'type-error :datum x :expected-type 'character))))

(defun char= (character &rest more-characters)
  (unless (characterp character)
    (error 'type-error :datum character :expected-type 'character))
  (%require-char-list more-characters)
  (let ((c0 (char-code character)))
    (labels ((lp (xs)
               (if (null xs)
                   t
                   (and (= c0 (char-code (car xs))) (lp (cdr xs))))))
      (lp more-characters))))

(defun char/= (character &rest more-characters)
  (let ((all (cons character more-characters)))
    (%require-char-list all)
    (labels ((no-dup (c rest)
               (if (null rest)
                   t
                   (and (/= (char-code c) (char-code (car rest)))
                        (no-dup c (cdr rest)))))
             (lp (xs)
               (if (null xs)
                   t
                   (and (no-dup (car xs) (cdr xs)) (lp (cdr xs))))))
      (lp all))))

(defun char< (character &rest more-characters)
  (unless (characterp character)
    (error 'type-error :datum character :expected-type 'character))
  (%require-char-list more-characters)
  (labels ((lp (prev xs)
             (if (null xs)
                 t
                 (let ((nxt (char-code (car xs))))
                   (and (< prev nxt) (lp nxt (cdr xs)))))))
    (lp (char-code character) more-characters)))

(defun char> (character &rest more-characters)
  (unless (characterp character)
    (error 'type-error :datum character :expected-type 'character))
  (%require-char-list more-characters)
  (labels ((lp (prev xs)
             (if (null xs)
                 t
                 (let ((nxt (char-code (car xs))))
                   (and (> prev nxt) (lp nxt (cdr xs)))))))
    (lp (char-code character) more-characters)))

(defun char<= (character &rest more-characters)
  (unless (characterp character)
    (error 'type-error :datum character :expected-type 'character))
  (%require-char-list more-characters)
  (labels ((lp (prev xs)
             (if (null xs)
                 t
                 (let ((nxt (char-code (car xs))))
                   (and (<= prev nxt) (lp nxt (cdr xs)))))))
    (lp (char-code character) more-characters)))

(defun char>= (character &rest more-characters)
  (unless (characterp character)
    (error 'type-error :datum character :expected-type 'character))
  (%require-char-list more-characters)
  (labels ((lp (prev xs)
             (if (null xs)
                 t
                 (let ((nxt (char-code (car xs))))
                   (and (>= prev nxt) (lp nxt (cdr xs)))))))
    (lp (char-code character) more-characters)))

(defun %char-fold-code (ch)
  (char-code (char-upcase ch)))

(defun char-equal (character &rest more-characters)
  (unless (characterp character)
    (error 'type-error :datum character :expected-type 'character))
  (%require-char-list more-characters)
  (let ((c0 (%char-fold-code character)))
    (labels ((lp (xs)
               (if (null xs)
                   t
                   (and (= c0 (%char-fold-code (car xs))) (lp (cdr xs))))))
      (lp more-characters))))

(defun char-not-equal (character &rest more-characters)
  (let ((all (cons character more-characters)))
    (%require-char-list all)
    (labels ((no-dup (c rest)
               (if (null rest)
                   t
                   (and (/= (%char-fold-code c) (%char-fold-code (car rest)))
                        (no-dup c (cdr rest)))))
             (lp (xs)
               (if (null xs)
                   t
                   (and (no-dup (car xs) (cdr xs)) (lp (cdr xs))))))
      (lp all))))

(defun char-lessp (character &rest more-characters)
  (unless (characterp character)
    (error 'type-error :datum character :expected-type 'character))
  (%require-char-list more-characters)
  (labels ((lp (prev xs)
             (if (null xs)
                 t
                 (let ((nxt (%char-fold-code (car xs))))
                   (and (< prev nxt) (lp nxt (cdr xs)))))))
    (lp (%char-fold-code character) more-characters)))

(defun char-greaterp (character &rest more-characters)
  (unless (characterp character)
    (error 'type-error :datum character :expected-type 'character))
  (%require-char-list more-characters)
  (labels ((lp (prev xs)
             (if (null xs)
                 t
                 (let ((nxt (%char-fold-code (car xs))))
                   (and (> prev nxt) (lp nxt (cdr xs)))))))
    (lp (%char-fold-code character) more-characters)))

(defun char-not-greaterp (character &rest more-characters)
  (unless (characterp character)
    (error 'type-error :datum character :expected-type 'character))
  (%require-char-list more-characters)
  (labels ((lp (prev xs)
             (if (null xs)
                 t
                 (let ((nxt (%char-fold-code (car xs))))
                   (and (<= prev nxt) (lp nxt (cdr xs)))))))
    (lp (%char-fold-code character) more-characters)))

(defun char-not-lessp (character &rest more-characters)
  (unless (characterp character)
    (error 'type-error :datum character :expected-type 'character))
  (%require-char-list more-characters)
  (labels ((lp (prev xs)
             (if (null xs)
                 t
                 (let ((nxt (%char-fold-code (car xs))))
                   (and (>= prev nxt) (lp nxt (cdr xs)))))))
    (lp (%char-fold-code character) more-characters)))

;;; ---- Character Names (CLHS §13.1.7, R3) ----

(defvar *%char-name-table*
  '((0 . "Nul")
    (8 . "Backspace")
    (9 . "Tab")
    (10 . "Newline")
    (12 . "Page")
    (13 . "Return")
    (27 . "Escape")
    (32 . "Space")
    (127 . "Rubout")))

(defvar *%name-char-aliases*
  '(("NULL" . 0) ("NUL" . 0)
    ("BACKSPACE" . 8) ("BS" . 8)
    ("TAB" . 9) ("HT" . 9)
    ("NEWLINE" . 10) ("LINEFEED" . 10) ("LF" . 10)
    ("VT" . 11) ("VTAB" . 11)
    ("PAGE" . 12) ("FF" . 12)
    ("RETURN" . 13) ("CR" . 13)
    ("ESC" . 27) ("ESCAPE" . 27)
    ("SPACE" . 32) ("SP" . 32)
    ("RUBOUT" . 127) ("DEL" . 127) ("DELETE" . 127)))

(defun %str-ci-eq (s1 s2)
  (let ((n (length s1)))
    (and (= n (length s2))
         (let ((i 0) (ok t))
           (tagbody
            lp
              (when (and ok (< i n))
                (unless (char-equal (char s1 i) (char s2 i))
                  (setq ok nil))
                (setq i (1+ i))
                (go lp)))
           ok))))

(defun %hex-string (n)
  (if (= n 0)
      "0"
      (let ((digits nil)
            (cur n)
            (hex-chars #("0" "1" "2" "3" "4" "5" "6" "7" "8" "9" "A" "B" "C" "D" "E" "F")))
        (tagbody
         lp
           (when (> cur 0)
             (setq digits (cons (svref hex-chars (rem cur 16)) digits))
             (setq cur (truncate cur 16))
             (go lp)))
        (apply #'concatenate-strings digits))))

(defun char-name (character)
  (unless (characterp character)
    (error 'type-error :datum character :expected-type 'character))
  (let ((c (char-code character))
        (cur *%char-name-table*)
        (hit nil))
    (tagbody
     lp
       (when (consp cur)
         (if (= (caar cur) c)
             (setq hit (cdar cur))
             (progn (setq cur (cdr cur)) (go lp)))))
    (cond (hit hit)
          ((and (>= c 33) (<= c 126)) nil)
          (t (concatenate-strings "U+" (%hex-string c))))))

(defun name-char (name)
  (when (characterp name)
    (return-from name-char name))
  (let ((s (cond ((stringp name) name)
                 ((symbolp name) (symbol-name name))
                 (t (error 'type-error :datum name :expected-type '(or string symbol character))))))
    (let ((n (length s)))
      (when (= n 1)
        (return-from name-char (char s 0)))
      (let ((cur *%name-char-aliases*)
            (found nil))
        (tagbody
         lp
           (when (consp cur)
             (if (%str-ci-eq s (caar cur))
                 (setq found (code-char (cdar cur)))
                 (progn (setq cur (cdr cur)) (go lp)))))
        (when found
          (return-from name-char found))
        ;; Support U+XXXX / UXXXX hex names
        (let ((start (cond ((and (>= n 3) (char-equal (char s 0) #\U) (char= (char s 1) #\+)) 2)
                           ((and (>= n 2) (char-equal (char s 0) #\U)) 1)
                           (t nil))))
          (when start
            (let ((acc 0)
                  (i start)
                  (valid t))
              (tagbody
               hlp
                 (when (and valid (< i n))
                   (let ((d (digit-char-p (char s i) 16)))
                     (if d
                         (setq acc (+ (* acc 16) d))
                         (setq valid nil)))
                   (setq i (1+ i))
                   (go hlp)))
              (when (and valid (< acc char-code-limit))
                (return-from name-char (code-char acc))))))
        nil))))

;;; Register Chapter 13 functions in *%fdef-alist*
(unless (cl::%ctrl-compiled-runtime-p)
  (setq *%fdef-alist*
        (list* (cons 'character #'character)
               (cons 'characterp (lambda (x) (characterp x)))
               (cons 'char-code #'char-code)
               (cons 'code-char #'code-char)
               (cons 'char-int #'char-int)
               (cons 'char-name #'char-name)
               (cons 'name-char #'name-char)
               (cons 'standard-char-p #'standard-char-p)
               (cons 'graphic-char-p #'graphic-char-p)
               (cons 'alpha-char-p #'alpha-char-p)
               (cons 'alphanumericp #'alphanumericp)
               (cons 'digit-char-p #'digit-char-p)
               (cons 'digit-char #'digit-char)
               (cons 'upper-case-p #'upper-case-p)
               (cons 'lower-case-p #'lower-case-p)
               (cons 'both-case-p #'both-case-p)
               (cons 'char-upcase #'char-upcase)
               (cons 'char-downcase #'char-downcase)
               (cons 'char= #'char=)
               (cons 'char/= #'char/=)
               (cons 'char< #'char<)
               (cons 'char> #'char>)
               (cons 'char<= #'char<=)
               (cons 'char>= #'char>=)
               (cons 'char-equal #'char-equal)
               (cons 'char-not-equal #'char-not-equal)
               (cons 'char-lessp #'char-lessp)
               (cons 'char-greaterp #'char-greaterp)
               (cons 'char-not-greaterp #'char-not-greaterp)
               (cons 'char-not-lessp #'char-not-lessp)
               *%fdef-alist*))
  (cl::$set-fdefinition 'characterp (lambda (x) (characterp x))))

(in-package "COMMON-LISP-USER")

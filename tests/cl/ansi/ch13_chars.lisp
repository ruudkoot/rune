;;;; ANSI Common Lisp Chapter 13: Characters tests (M14).
;;;; Differential suite across rlisp (ClInterp, runevm -O0/-O2 --jit=off/all,
;;;; runevm-stack), SBCL, and CLISP.

(defun show (label val)
  (write-string label)
  (write-string ": ")
  (prin1 val)
  (terpri))

;;; 1. CHAR-CODE-LIMIT, CHAR-CODE, CODE-CHAR, CHAR-INT
(show "char-limit" (list char-code-limit (= char-code-limit #x110000)))
(show "code-roundtrip"
      (list (char-code #\A)
            (char-code #\Space)
            (char-code #\Newline)
            (char= (code-char 65) #\A)
            (char= (code-char 955) (code-char #x03BB))
            (char-code (code-char #x10FFFF))
            (char-code (code-char 0))
            (= (char-int #\Z) (char-code #\Z))))

;;; 2. CHAR-NAME & NAME-CHAR (CLHS §13.1.7, R3)
(show "char-names-1"
      (list (char-name #\Space)
            (char-name #\Newline)
            (char-name #\Tab)
            (char-name #\Page)
            (char-name #\Rubout)
            (char-name #\Return)
            (char-name #\Backspace)))
(show "char-names-2"
      (list (char= (name-char "space") #\Space)
            (char= (name-char "NEWLINE") #\Newline)
            (char= (name-char "Tab") #\Tab)
            (char= (name-char "Page") #\Page)
            (char= (name-char "Rubout") #\Rubout)
            (char= (name-char "Linefeed") #\Newline)
            (char= (name-char "Return") #\Return)
            (char= (name-char "Backspace") #\Backspace)
            (char= (name-char 'space) #\Space)
            (name-char "NoSuchCharNameXYZ")))

(show "char-name-roundtrip"
      (let ((ok t))
        (dolist (c (list #\Space #\Newline #\Tab #\Page #\Rubout #\Return #\Backspace))
          (let ((nm (char-name c)))
            (unless (and nm (char= (name-char nm) c))
              (setq ok nil))))
        ok))

;;; 3. Predicates
(show "standard-char-p"
      (list (standard-char-p #\A)
            (standard-char-p #\Space)
            (standard-char-p #\Newline)
            (not (standard-char-p #\Tab))
            (not (standard-char-p (code-char 200)))))

(show "graphic-char-p"
      (list (graphic-char-p #\Space)
            (graphic-char-p #\~)
            (not (graphic-char-p #\Newline))
            (not (graphic-char-p #\Tab))
            (not (graphic-char-p (code-char 0)))))

(show "alpha-case-preds"
      (list (alpha-char-p #\a)
            (alpha-char-p #\Z)
            (not (alpha-char-p #\0))
            (not (alpha-char-p #\$))
            (upper-case-p #\A)
            (not (upper-case-p #\a))
            (not (upper-case-p #\5))
            (lower-case-p #\z)
            (not (lower-case-p #\Z))
            (not (lower-case-p #\5))
            (both-case-p #\a)
            (both-case-p #\A)
            (not (both-case-p #\0))
            (alphanumericp #\A)
            (alphanumericp #\9)
            (not (alphanumericp #\_))))

(show "digits"
      (list (digit-char-p #\0)
            (digit-char-p #\9)
            (digit-char-p #\a)
            (digit-char-p #\f 16)
            (digit-char-p #\F 16)
            (digit-char-p #\g 16)
            (digit-char-p #\z 36)
            (char= (digit-char 0) #\0)
            (char= (digit-char 9) #\9)
            (char= (digit-char 10 16) #\A)
            (char= (digit-char 35 36) #\Z)
            (digit-char 10)
            (digit-char 36 36)))

;;; 4. Case conversions
(show "case-conv"
      (list (char= (char-upcase #\a) #\A)
            (char= (char-upcase #\A) #\A)
            (char= (char-upcase #\9) #\9)
            (char= (char-downcase #\Z) #\z)
            (char= (char-downcase #\z) #\z)
            (char= (char-downcase #\!) #\!)))

;;; 5. Case-sensitive & case-insensitive comparisons
(show "char-cmp"
      (list (char= #\a)
            (char= #\a #\a #\a)
            (not (char= #\a #\A))
            (char/= #\a #\b #\c)
            (not (char/= #\a #\b #\a))
            (char< #\a #\b #\c)
            (not (char< #\a #\a))
            (char> #\c #\b #\a)
            (char<= #\a #\a #\b)
            (char>= #\b #\b #\a)))

(show "char-ci-cmp"
      (list (char-equal #\a)
            (char-equal #\a #\A #\a)
            (not (char-equal #\a #\b))
            (char-not-equal #\a #\b #\c)
            (not (char-not-equal #\a #\b #\A))
            (char-lessp #\a #\B #\c)
            (not (char-lessp #\a #\A))
            (char-greaterp #\C #\b #\a)
            (char-not-greaterp #\a #\A #\b)
            (char-not-lessp #\B #\b #\a)))

(show "first-class-char-fns"
      (list (funcall #'char= #\x #\x)
            (funcall #'char-equal #\x #\X)
            (funcall #'alpha-char-p #\q)
            (char= (funcall #'char-upcase #\m) #\M)))

;;; 6. CHARACTERP & EXTENDED-CHAR type
(show "characterp-and-extended-char"
      (list (characterp #\A)
            (characterp #\Space)
            (not (characterp "A"))
            (not (characterp 65))
            (funcall #'characterp #\z)
            (multiple-value-list (subtypep 'extended-char 'character))
            (not (typep #\A 'extended-char))
            (typep (code-char #x03BB) 'character)))

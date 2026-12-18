;;;; ANSI Common Lisp Chapter 19: Pathnames & Logical Pathnames tests (M21).
;;;; Differential suite across rlisp, SBCL, and CLISP (-ansi).

(defun check (label expected actual)
  (write-string label)
  (write-string ": ")
  (prin1 actual)
  (terpri)
  (unless (equal actual expected)
    (error "FAIL: ~A expected ~S, got ~S" label expected actual))
  actual)

(defun check-pred (label pred actual)
  (write-string label)
  (write-string ": ")
  (prin1 actual)
  (terpri)
  (unless (funcall pred actual)
    (error "FAIL: ~A failed predicate on ~S" label actual))
  actual)

;;; 1. Reader #P"..." syntax, predicates & type system
(let ((p1 #P"/tmp/alpha/beta.lisp")
      (p2 (parse-namestring "/tmp/alpha/beta.lisp"))
      (p3 (make-pathname :directory '(:absolute "tmp" "alpha")
                         :name "beta" :type "lisp")))
  (check "preds-and-types" '(t t t t t t t t t t)
         (list (pathnamep p1)
              (pathnamep p2)
              (pathnamep p3)
              (not (pathnamep "/tmp/alpha/beta.lisp"))
              (not (typep p1 'logical-pathname))
              (typep p1 'pathname)
              (not (typep p1 'logical-pathname))
              (subtypep 'logical-pathname 'pathname)
              (equal p1 p2)
              (equal p2 p3))))

;;; 2. Physical namestring parsing & component extraction
(let ((dotfile (parse-namestring "/tmp/.bashrc"))
      (trailing (parse-namestring "/tmp/foo."))
      (twodots (parse-namestring "/tmp/a.b.c"))
      (root (parse-namestring "/"))
      (rel (parse-namestring "sub/dir/file.txt")))
  (check "physical-parse"
         '((:absolute "tmp") ".bashrc" nil "foo" "" "a.b" "c" (:absolute)
           nil nil "/" (:relative "sub" "dir") "file" "txt" "file.txt"
           "sub/dir/" "sub/dir/file.txt")
         (list (pathname-directory dotfile)
              (pathname-name dotfile)
              (pathname-type dotfile)
              (pathname-name trailing)
              (pathname-type trailing)
              (pathname-name twodots)
              (pathname-type twodots)
              (pathname-directory root)
              (pathname-name root)
              (pathname-type root)
              (namestring root)
              (pathname-directory rel)
              (pathname-name rel)
              (pathname-type rel)
              (file-namestring rel)
              (directory-namestring rel)
              (namestring rel))))

;;; 3. :CASE :LOCAL vs :CASE :COMMON
(let ((p-lower (parse-namestring "/tmp/foo/bar.lisp"))
      (p-mixed (parse-namestring "/tmp/MixedCase/UPPER.TXT"))
      (p-made (make-pathname :directory '(:absolute "TMP" "MixedCase")
                             :name "BAZ"
                             :type "LISP"
                             :case :common)))
  (check "case-conversion"
         '("bar" "BAR" "LISP" (:absolute "TMP" "MixedCase") "upper"
           "txt" "/tmp/MixedCase/baz.lisp")
         (list (pathname-name p-lower :case :local)
              (pathname-name p-lower :case :common)
              (pathname-type p-lower :case :common)
              (pathname-directory p-mixed :case :common)
              (pathname-name p-mixed :case :common)
              (pathname-type p-mixed :case :common)
              (namestring p-made))))

;;; 4. MERGE-PATHNAMES, :BACK collapse vs :UP, *DEFAULT-PATHNAME-DEFAULTS*, ENOUGH-NAMESTRING
(let ((d1 (make-pathname :directory '(:absolute "a" "b") :name "def" :type "lisp"))
      (r1 (make-pathname :directory '(:relative "c" :back "d") :name "f"))
      (r2 (make-pathname :directory '(:relative "c" :up "d") :name "f"))
      (s1 (make-pathname :directory '(:absolute "tmp" "sub" "deep") :name "x" :type "txt"))
      (s2 (make-pathname :directory '(:absolute "tmp"))))
  (check-pred "merge-and-enough"
              (lambda (v)
                (and (equal (first v) "/a/b/d/f.lisp")
                     (not (null (member (second v) '("/a/b/c/../d/f.lisp" "/a/b/d/f.lisp") :test #'string=)))
                     (equal (third v) "/work/item.dat")
                     (equal (fourth v) "sub/deep/x.txt")
                     (not (null (member (fifth v) '("" "a.txt") :test #'string=)))))
              (list (namestring (merge-pathnames r1 d1))
                    (namestring (merge-pathnames r2 d1))
                    (let ((*default-pathname-defaults* (make-pathname :directory '(:absolute "work") :type "dat")))
                      (namestring (merge-pathnames "item")))
                    (enough-namestring s1 s2)
                    (enough-namestring (make-pathname :directory '(:absolute "tmp") :name "a" :type "txt")
                                       (make-pathname :directory '(:absolute "tmp") :name "a" :type "txt")))))

;;; 5. PARSE-NAMESTRING :START / :END / :JUNK-ALLOWED & multiple values
(multiple-value-bind (p pos) (parse-namestring "xx/tmp/hello.txt!!" nil *default-pathname-defaults* :start 2 :end 16)
  (check-pred "parse-namestring-mv"
              (lambda (v)
                (and (equal (first v) "/tmp/hello.txt")
                     (not (null (member (second v) '(14 16))))))
              (list (namestring p) pos)))

;;; 6. Wildcards: WILD-PATHNAME-P, PATHNAME-MATCH-P, TRANSLATE-PATHNAME (incl. ** and multi-*)
(let ((src (parse-namestring "/src/a/b/foo-1-2.lisp"))
      (pat (parse-namestring "/src/**/foo-*-*.lisp"))
      (dst (parse-namestring "/out/**/bar-*-*.fasl"))
      (zero-lvl (parse-namestring "/src/foo-9-0.lisp")))
  (check "wildcards-and-translate"
         '(t t t nil t t t t "/out/a/b/bar-1-2.fasl" "/out/bar-9-0.fasl")
         (list (not (null (wild-pathname-p pat)))
              (not (null (wild-pathname-p pat :directory)))
              (not (null (wild-pathname-p pat :name)))
              (wild-pathname-p pat :type)
              (not (wild-pathname-p src))
              (pathname-match-p src pat)
              (pathname-match-p zero-lvl pat)
              (not (pathname-match-p (parse-namestring "/other/a/foo-1-2.lisp") pat))
              (namestring (translate-pathname src pat dst))
              (namestring (translate-pathname zero-lvl pat dst)))))

;;; 7. Logical pathnames (CLHS §19.3.1), translations & case folding
(setf (logical-pathname-translations "M21PROJ")
      '(("sub;**;*.*.*" "/tmp/m21_proj/sub/**/*.*")
        ("**;*.*.*" "/tmp/m21_proj/**/*.*")))
(setf (logical-pathname-translations "M21ALIAS")
      '(("**;*.*.*" "M21PROJ:sub;**;*.*.*")))

(let ((lp-abs (logical-pathname "m21proj:a;b;file-one.lisp.newest"))
      (lp-rel (logical-pathname "M21PROJ:;rel;two.txt"))
      (lp-root (logical-pathname "M21PROJ:top.lisp"))
      (lp-chain (logical-pathname "m21alias:deep;item.dat")))
  (check "logical-pathnames"
         '(t t t t t "M21PROJ" (:absolute "A" "B") "FILE-ONE" "LISP"
           :newest "M21PROJ:A;B;FILE-ONE.LISP.NEWEST"
           (:relative "REL") "M21PROJ:;REL;TWO.TXT" (:absolute)
           "/tmp/m21_proj/a/b/file-one.lisp"
           "/tmp/m21_proj/sub/mod/x.lisp"
           "/tmp/m21_proj/sub/deep/item.dat" t nil)
         (list (typep lp-abs 'logical-pathname)
              (pathnamep lp-abs)
              (typep lp-abs 'logical-pathname)
              (typep lp-abs 'pathname)
              (not (null (pathname-host lp-abs)))
              (host-namestring lp-abs)
              (pathname-directory lp-abs)
              (pathname-name lp-abs)
              (pathname-type lp-abs)
              (pathname-version lp-abs)
              (namestring lp-abs)
              (pathname-directory lp-rel)
              (namestring lp-rel)
              (pathname-directory lp-root)
              (namestring (translate-logical-pathname lp-abs))
              (namestring (translate-logical-pathname (logical-pathname "M21PROJ:sub;mod;x.lisp")))
              (namestring (translate-logical-pathname lp-chain))
              (equal lp-abs (logical-pathname "M21PROJ:A;B;FILE-ONE.LISP.NEWEST"))
              (load-logical-pathname-translations "M21PROJ")))
  (check "logical-pathname-compound-typep" '(t nil)
         (list (typep lp-abs '(or integer logical-pathname))
               (typep 42 '(and logical-pathname integer)))))

;;; 8. Condition signaling: PARSE-ERROR, FILE-ERROR, TYPE-ERROR
(check "conditions"
       '(:logical-bad-error :bad-word-error :missing-host-error
         :load-missing-error :type-error)
       (list (handler-case (progn (logical-pathname "/not/logical") :ok)
               (error () :logical-bad-error))
             (handler-case (progn (parse-namestring "M21PROJ:bad_char;x.lisp" "M21PROJ") :ok)
               (error () :bad-word-error))
             (handler-case (progn (logical-pathname-translations "NO-SUCH-HOST-M21") :ok)
               (type-error () :missing-host-error))
             (handler-case (progn (load-logical-pathname-translations "NO-SUCH-HOST-M21") :ok)
               (error () :load-missing-error))
             (handler-case (progn (pathname 12345) :ok)
               (type-error () :type-error))))

;;; 9. PATHNAME-DEVICE
(check "pathname-device" '(t t t)
       (let ((p (make-pathname :device :unspecific :name "foo" :type "txt")))
         (list (pathnamep p)
               (string= (pathname-name p) "foo")
               (let ((d (pathname-device (pathname "/tmp/abc.txt"))))
                 (or (null d) (keywordp d) (stringp d))))))

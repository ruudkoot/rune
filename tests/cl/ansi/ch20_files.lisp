;;;; ANSI Common Lisp Chapter 20: Filesystem Operations tests (M21).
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

(let* ((pool-dir "/tmp/rlisp_ch20_test_dir_pool/")
       (claim
         (progn
           (ensure-directories-exist pool-dir)
           (let ((rs (make-random-state t)))
             (loop for i from 0 below 1000
                   for tag = (format nil "r~D_~D_~D"
                                     (get-universal-time)
                                     (mod (abs (get-internal-real-time)) 1000000)
                                     (+ i (random 100000000 rs)))
                   for lock = (concatenate 'string pool-dir tag ".lock")
                   for dir = (concatenate 'string pool-dir tag "/")
                   for lock-won = (and (not (probe-file lock))
                                       (ignore-errors
                                         (with-open-file (s lock
                                                            :direction :output
                                                            :if-exists :error
                                                            :if-does-not-exist :create)
                                           (write-char #\1 s)
                                           t)))
                   when lock-won
                     do (if (nth-value 1 (ensure-directories-exist dir))
                            (return (cons dir lock))
                            (ignore-errors (delete-file lock)))
                   finally (error "ch20_files: unable to claim unique temp directory")))))
       (base-dir (car claim))
       (lock-file (cdr claim))
       (sub-dir (merge-pathnames (make-pathname :directory '(:relative "sub" "nested"))
                                 (parse-namestring base-dir)))
       (f1 (merge-pathnames (make-pathname :name "alpha" :type "txt") sub-dir))
       (f2 (merge-pathnames (make-pathname :name "beta" :type "txt") sub-dir))
       (f3 (merge-pathnames (make-pathname :name "gamma" :type "log")
                            (parse-namestring base-dir)))
       (f-renamed (merge-pathnames (make-pathname :name "alpha-moved" :type "txt") sub-dir)))
  (labels ((safe-del (p)
             (when (probe-file p)
               (ignore-errors (delete-file p)))))
    (unwind-protect
        (progn
          ;; 1. ENSURE-DIRECTORIES-EXIST
          (multiple-value-bind (ens1 created1) (ensure-directories-exist f1)
            (multiple-value-bind (ens2 created2) (ensure-directories-exist f1)
              (check "ensure-directories" '(t t t "sub/nested/alpha.txt")
                     (list (pathnamep ens1)
                           (if created1 t nil)
                           (null created2)
                           (enough-namestring ens2 (parse-namestring base-dir))))))

          ;; 2. Create test files & PROBE-FILE / TRUENAME
          (check "probe-missing" '(nil :file-error)
                 (list (probe-file f1)
                       (handler-case (progn (truename f1) :unexpected)
                         (file-error () :file-error))))

          (dolist (p (list f1 f2 f3))
            (with-open-file (out p :direction :output :if-exists :supersede :if-does-not-exist :create)
              (write-string "ch20-test" out)))

          (let ((pf1 (probe-file f1))
                (tr1 (truename f1)))
            (check "probe-and-truename" '(t t t "alpha" "txt")
                   (list (pathnamep pf1)
                         (pathnamep tr1)
                         (equal pf1 tr1)
                         (pathname-name tr1)
                         (pathname-type tr1))))

          ;; 3. DIRECTORY wildcard & :WILD-INFERIORS search (sorted for determinism)
          (let ((pat-all (merge-pathnames (make-pathname :directory '(:relative :wild-inferiors)
                                                         :name :wild :type "txt")
                                          (parse-namestring base-dir)))
                (pat-sub (merge-pathnames (make-pathname :directory '(:relative "sub" :wild)
                                                         :name :wild :type :wild)
                                          (parse-namestring base-dir))))
            (let ((res-all (sort (mapcar #'file-namestring (directory pat-all)) #'string<))
                  (res-sub (sort (mapcar #'file-namestring (directory pat-sub)) #'string<)))
              (check "directory-wildcards" '(("alpha.txt" "beta.txt") ("alpha.txt" "beta.txt"))
                     (list res-all res-sub))))

          ;; 4. FILE-AUTHOR & FILE-WRITE-DATE
          (let ((auth (file-author f1))
                (wdate (file-write-date f1)))
            (check-pred "file-metadata"
                        (lambda (v)
                          (and (or (eq (first v) t) (null (first v)))
                               (equal (cdr v) '(t :author-file-error :date-file-error))))
                        (list (and (stringp auth) (> (length auth) 0))
                              (and (integerp wdate) (> wdate 3800000000))
                              (handler-case (progn (file-author (merge-pathnames "no-such-file.txt" base-dir)) :ok)
                                (file-error () :author-file-error))
                              (handler-case (progn (file-write-date (merge-pathnames "no-such-file.txt" base-dir)) :ok)
                                (file-error () :date-file-error)))))

          ;; 5. RENAME-FILE (3 return values)
          (let ((old-tr-before (truename f1)))
            (multiple-value-bind (merged old-tr new-tr) (rename-file f1 f-renamed)
              (check "rename-file" '(t t t t t "alpha-moved.txt")
                     (list (pathnamep merged)
                           (equal old-tr old-tr-before)
                           (equal new-tr (truename f-renamed))
                           (null (probe-file f1))
                           (not (null (probe-file f-renamed)))
                           (file-namestring new-tr)))))

          ;; 6. Logical pathname integration with Ch 20 FS operations
          (setf (logical-pathname-translations "M21CH20")
                (list (list "**;*.*.*" (concatenate 'string base-dir "**/*.*"))))
          (let* ((lp (logical-pathname "M21CH20:sub;nested;beta.txt"))
                 (lp-tr (truename lp))
                 (lp-dir (mapcar #'file-namestring (directory (logical-pathname "M21CH20:sub;nested;*.txt")))))
            (check "logical-fs-ops" '(t ("alpha-moved.txt" "beta.txt"))
                   (list (equal lp-tr (truename f2))
                         (sort lp-dir #'string<))))

          ;; 7. DELETE-FILE & wildcard FILE-ERROR checks
          (let ((del-ok (delete-file f-renamed)))
            (check-pred "delete-and-errors"
                        (lambda (v)
                          (and (eq (first v) t)
                               (eq (second v) t)
                               (not (null (member (third v) '(:delete-missing-error :ok))))
                               (eq (fourth v) :wild-truename-error)))
                        (list (if del-ok t nil)
                              (null (probe-file f-renamed))
                              (handler-case (progn (delete-file f-renamed) :ok)
                                (file-error () :delete-missing-error))
                              (handler-case (progn (truename (merge-pathnames "*.txt" base-dir)) :ok)
                                (file-error () :wild-truename-error))))))

      ;; Cleanup created files
      (safe-del f1)
      (safe-del f-renamed)
      (safe-del f2)
      (safe-del f3)
      (safe-del lock-file))))

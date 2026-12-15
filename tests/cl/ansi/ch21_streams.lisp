;;;; ANSI Common Lisp Chapter 21: Streams & Stream Operations tests (M22).
;;;; Differential suite across rlisp (ClInterp, runevm -O0, runevm -O2,
;;;; runevm-stack), SBCL, and CLISP (-ansi).

(defun show (label val)
  (write-string label)
  (write-string ": ")
  (prin1 val)
  (terpri))

(defmacro catch-cond (cond-type &body body)
  (if (macro-function 'handler-case)
      `(handler-case (progn ,@body)
         (,cond-type (c)
           (list :caught ',cond-type
                 (if (typep c 'stream-error)
                     (streamp (stream-error-stream c))
                     t))))
      (let ((blk (gensym "CATCH"))
            (hb (intern "$HANDLER-BIND" "COMMON-LISP")))
        `(block ,blk
           (,hb
            (list (cons ',cond-type
                        (lambda (c)
                          (return-from ,blk
                            (list :caught ',cond-type
                                  (if (typep c 'stream-error)
                                      (streamp (stream-error-stream c))
                                      t))))))
            (lambda () ,@body))))))

(defmacro safe-exec (&body body)
  (if (macro-function 'ignore-errors)
      `(ignore-errors ,@body)
      (let ((blk (gensym "SAFE"))
            (hb (intern "$HANDLER-BIND" "COMMON-LISP")))
        `(block ,blk
           (,hb
            (list (cons 'error (lambda (c) (declare (ignore c)) (return-from ,blk nil))))
            (lambda () ,@body))))))

(defvar *ch21-syn-var* nil)

;;; 1. Standard stream special variables & stream designators
(show "std-vars-streamp"
      (list (streamp *standard-input*)
            (input-stream-p *standard-input*)
            (streamp *standard-output*)
            (output-stream-p *standard-output*)
            (streamp *error-output*)
            (output-stream-p *error-output*)
            (streamp *trace-output*)
            (output-stream-p *trace-output*)
            (streamp *terminal-io*)
            (input-stream-p *terminal-io*)
            (output-stream-p *terminal-io*)
            (streamp *debug-io*)
            (streamp *query-io*)))

;;; 2. No Gray-stream symbol leakage in ANSI CL package
(show "no-gray-leak"
      (list (not (fboundp 'fundamental-stream-p))
            (not (fboundp 'stream-read-char))
            (not (fboundp 'stream-write-char))))

;;; 3. Stream class typep / type-of / subtypep hierarchy across all 7 classes
(show "stream-subtypes"
      (list (subtypep 'file-stream 'stream)
            (subtypep 'string-stream 'stream)
            (subtypep 'synonym-stream 'stream)
            (subtypep 'broadcast-stream 'stream)
            (subtypep 'concatenated-stream 'stream)
            (subtypep 'two-way-stream 'stream)
            (subtypep 'echo-stream 'stream)
            (not (subtypep 'file-stream 'string-stream))))

;;; 4. STRING-STREAM: input, output, file-position, unread-char, peek-char, read-line
(let ((si (make-string-input-stream "  abc" 1 5))
      (so (make-string-output-stream)))
  (show "str-stream-types"
        (list (streamp si)
              (typep si 'string-stream)
              (typep si 'stream)
              (not (typep si 'file-stream))
              (eq (type-of si) 'string-stream)
              (eq (type-of so) 'string-stream)
              (input-stream-p si)
              (not (output-stream-p si))
              (output-stream-p so)
              (not (input-stream-p so))
              (open-stream-p si)
              (open-stream-p so)
              (not (interactive-stream-p si))
              (not (null (stream-external-format si)))))

  ;; peek-char nil, t, and char peek-type; unread-char; file-position
  (let* ((p0 (file-position si))
         (pk-t (peek-char t si))
         (p1 (file-position si))
         (ch1 (read-char si))
         (pk-c (peek-char #\c si))
         (ch2 (read-char si)))
    (unread-char ch2 si)
    (let ((ch2-again (read-char si))
          (eof-res (read-char si nil :eof)))
      (file-position si :start)
      (let ((after-start (read-char si)))
        (file-position si :end)
        (let ((after-end (read-char si nil :at-end)))
          (file-position si 2)
          (let ((at-2 (read-char si)))
            (show "str-in-ops"
                  (list p0 pk-t p1 ch1 pk-c ch2 ch2-again eof-res
                        (char= after-start #\Space) after-end at-2)))))))

  ;; string-output-stream accumulation + get-output-stream-string clears buffer
  (write-string "hello" so)
  (let ((fp-so (file-position so)))
    (write-char #\! so)
    (let ((s1 (get-output-stream-string so))
          (s2 (get-output-stream-string so)))
      (write-string "xyz" so :start 1 :end 3)
      (let ((s3 (get-output-stream-string so)))
        (show "str-out-ops" (list fp-so s1 s2 s3)))))

  ;; string-stream EOF error + stream-error-stream
  (file-position si :end)
  (show "str-in-eof-cond" (catch-cond end-of-file (read-char si t)))
  (close si)
  (close so)
  (show "str-closed" (list (open-stream-p si) (open-stream-p so)))
  (show "str-closed-err" (catch-cond stream-error (read-char si))))

;;; 5. WITH-INPUT-FROM-STRING & WITH-OUTPUT-TO-STRING
(let ((idx -1)
      (idx-abort -1))
  (multiple-value-bind (v1 v2)
      (with-input-from-string (s "0123456789" :index idx :start 2 :end 7)
        (values (read-char s) (read-char s)))
    (show "with-in-str-normal" (list v1 v2 idx)))
  (catch 'abort-in
    (with-input-from-string (s "abcdef" :index idx-abort :start 1 :end 5)
      (read-char s)
      (throw 'abort-in nil)))
  (show "with-in-str-abort-idx" idx-abort)

  (let ((out1 (with-output-to-string (s)
                (write-string "ab" s)
                (fresh-line s)
                (fresh-line s)
                (write-line "cd" s :start 0 :end 1))))
    (show "with-out-str-fresh" out1))

  (let ((buf (make-array 4 :element-type 'character :fill-pointer 1 :adjustable t
                         :initial-contents '(#\X #\a #\b #\c))))
    (multiple-value-bind (r1 r2)
        (with-output-to-string (s buf)
          (write-string "YZ!" s)
          (values 10 20))
      (show "with-out-str-place" (list r1 r2 (list (char buf 0) (char buf 1) (char buf 2) (char buf 3) (length buf)))))))

;;; 6. READ-LINE & NIL/T stream designators via *STANDARD-INPUT* / *STANDARD-OUTPUT*
(let ((res-lines nil))
  (with-input-from-string (in (concatenate 'string "first" (string #\Newline) "second"))
    (let ((*standard-input* in))
      (multiple-value-bind (l1 m1) (read-line)
        (multiple-value-bind (l2 m2) (read-line nil)
          (multiple-value-bind (l3 m3) (read-line nil nil :done)
            (setq res-lines (list l1 (if m1 t nil) l2 (if m2 t nil) l3 (if m3 t nil))))))))
  (show "read-line-std" res-lines))

(let ((captured
       (with-output-to-string (out)
         (let ((*standard-output* out))
           (write-string "A")
           (write-char #\B nil)
           (fresh-line)
           (fresh-line nil)
           (write-line "CDE" nil :start 1 :end 3)
           (terpri)
           (finish-output)
           (force-output)
           (clear-output)))))
  (show "std-out-designator" captured))

(let ((term-captured
       (with-output-to-string (tout)
         (let ((*terminal-io* (make-two-way-stream (make-string-input-stream "Q") tout)))
           (let ((ch (read-char t)))
             (write-char ch t)
             (write-string "!" t))))))
  (show "t-designator-term-io" term-captured))

;;; 7. SYNONYM-STREAM, BROADCAST-STREAM, CONCATENATED-STREAM, TWO-WAY-STREAM, ECHO-STREAM
(let* ((a (make-string-input-stream "ab"))
       (b (make-string-input-stream "cd"))
       (*ch21-syn-var* a)
       (syn (make-synonym-stream '*ch21-syn-var*)))
  (let ((c1 (read-char syn))
        (sym (synonym-stream-symbol syn)))
    (setq *ch21-syn-var* b)
    (let ((c2 (read-char syn))
          (tp (type-of syn))
          (inp-p (input-stream-p syn))
          (out-p (output-stream-p syn)))
      (close syn)
      (show "synonym-stream"
            (list (eq sym '*ch21-syn-var*)
                  (eq tp 'synonym-stream)
                  (typep syn 'synonym-stream)
                  c1 c2 inp-p out-p
                  (not (open-stream-p syn))
                  (open-stream-p a)
                  (open-stream-p b))))))

(let* ((o1 (make-string-output-stream))
       (o2 (make-string-output-stream))
       (eb (make-broadcast-stream))
       (b (make-broadcast-stream o1 o2)))
  (write-string "hi" b)
  (write-char #\! b)
  (finish-output b)
  (let ((streams-len (length (broadcast-stream-streams b)))
        (eb-et (stream-element-type eb))
        (eb-fresh (fresh-line eb)))
    (close b)
    (show "broadcast-stream"
          (list (eq (type-of b) 'broadcast-stream)
                (typep b 'broadcast-stream)
                (not (input-stream-p b))
                (output-stream-p b)
                streams-len
                (eq eb-et t)
                eb-fresh
                (not (open-stream-p b))
                (open-stream-p o1)
                (open-stream-p o2)
                (get-output-stream-string o1)
                (get-output-stream-string o2)))))

(let* ((i1 (make-string-input-stream "a"))
       (i2 (make-string-input-stream "bc"))
       (ec (make-concatenated-stream))
       (cs (make-concatenated-stream i1 i2)))
  (let* ((ec-et (stream-element-type ec))
         (c1 (read-char cs))
         (rem1 (length (concatenated-stream-streams cs)))
         (c2 (read-char cs))
         (rem2 (length (concatenated-stream-streams cs)))
         (c3 (read-char cs))
         (eof (read-char cs nil :eof))
         (rem3 (length (concatenated-stream-streams cs))))
    (close cs)
    (show "concatenated-stream"
          (list (eq (type-of cs) 'concatenated-stream)
                (typep cs 'concatenated-stream)
                (input-stream-p cs)
                (not (output-stream-p cs))
                ec-et
                c1 rem1 c2 rem2 c3 eof rem3
                (not (open-stream-p cs))
                (open-stream-p i1)
                (open-stream-p i2)))))

(let* ((in (make-string-input-stream "xy"))
       (out (make-string-output-stream))
       (tw (make-two-way-stream in out)))
  (write-string "12" tw)
  (let ((c1 (read-char tw))
        (same-in (eq (two-way-stream-input-stream tw) in))
        (same-out (eq (two-way-stream-output-stream tw) out)))
    (close tw)
    (show "two-way-stream"
          (list (eq (type-of tw) 'two-way-stream)
                (typep tw 'two-way-stream)
                (input-stream-p tw)
                (output-stream-p tw)
                c1 same-in same-out
                (not (open-stream-p tw))
                (open-stream-p in)
                (open-stream-p out)
                (get-output-stream-string out)))))

;; Echo stream: peek-char nil does not echo; unread-char does not re-echo; peek-char target echoes skipped chars only
(let* ((in (make-string-input-stream (concatenate 'string "  xyz" (string #\Newline) "tail")))
       (out (make-string-output-stream))
       (ec (make-echo-stream in out)))
  (let* ((pk1 (peek-char nil ec))
         (out-after-pk1 (get-output-stream-string out))
         (pk2 (peek-char t ec))
         (out-after-pk2 (get-output-stream-string out))
         (rx (read-char ec))
         (out-after-rx (get-output-stream-string out)))
    (unread-char rx ec)
    (let* ((rx2 (read-char ec))
           (out-after-rx2 (get-output-stream-string out))
           (pk-z (peek-char #\z ec))
           (out-after-pkz (get-output-stream-string out))
           (line1 (read-line ec))
           (out-after-line (get-output-stream-string out)))
      (write-string "!" ec)
      (let ((out-write (get-output-stream-string out)))
        (close ec)
        (show "echo-stream"
              (list (eq (type-of ec) 'echo-stream)
                    (typep ec 'echo-stream)
                    (input-stream-p ec)
                    (output-stream-p ec)
                    (eq (echo-stream-input-stream ec) in)
                    (eq (echo-stream-output-stream ec) out)
                    (char= pk1 #\Space) out-after-pk1
                    pk2 out-after-pk2
                    rx out-after-rx
                    rx2 out-after-rx2
                    pk-z out-after-pkz
                    line1 out-after-line
                    out-write
                    (not (open-stream-p ec))
                    (open-stream-p in)
                    (open-stream-p out)))))))

;;; 8. WITH-OPEN-STREAM & LISTEN & CLEAR-INPUT
(let* ((inner (make-string-input-stream "abc"))
       (val (with-open-stream (s inner)
              (list (open-stream-p s) (listen s) (read-char s)))))
  (show "with-open-stream" (list val (open-stream-p inner))))

;;; 9. FILE-STREAM: open, close, with-open-file, file-length, file-position, file-string-length,
;;;    pathname/truename, :io, :probe, :if-exists modes, :if-does-not-exist modes, :abort t, binary & sequences
(let ((f-txt "/tmp/rlisp_ch21_text.txt")
      (f-bin "/tmp/rlisp_ch21_bin.dat")
      (f-io "/tmp/rlisp_ch21_io.dat")
      (f-ren "/tmp/rlisp_ch21_ren.txt")
      (f-ren-bak "/tmp/rlisp_ch21_ren.txt.bak")
      (f-abort "/tmp/rlisp_ch21_abort.txt")
      (f-miss "/tmp/rlisp_ch21_missing.txt"))
  (labels ((del-if (p) (when (probe-file p) (safe-exec (delete-file p)))))
    (unwind-protect
         (progn
           (dolist (p (list f-txt f-bin f-io f-ren f-ren-bak f-abort f-miss))
             (del-if p))

           ;; :probe on missing returns NIL
           (show "open-probe-missing" (open f-miss :direction :probe))
           ;; :if-does-not-exist nil returns NIL
           (show "open-in-missing-nil" (open f-miss :direction :input :if-does-not-exist nil))
           ;; :if-does-not-exist :error signals FILE-ERROR
           (show "open-in-missing-err" (catch-cond file-error (open f-miss :direction :input :if-does-not-exist :error)))

           ;; Text file write + file-string-length + pathname + truename
           (with-open-file (out f-txt :direction :output :if-exists :supersede :if-does-not-exist :create)
             (write-string "Hello!" out)
             (show "file-str-ops"
                   (list (eq (type-of out) 'file-stream)
                         (typep out 'file-stream)
                         (pathnamep (pathname out))
                         (pathnamep (truename out))
                         (file-string-length out #\a)
                         (file-string-length out "abc")
                         (file-length out))))

           ;; :probe on existing returns closed FILE-STREAM
           (let ((pr (open f-txt :direction :probe)))
             (show "open-probe-exists"
                   (list (typep pr 'file-stream)
                         (not (open-stream-p pr))
                         (pathnamep (pathname pr)))))

           ;; :if-exists :error and :if-exists nil
           (show "open-exists-nil" (open f-txt :direction :output :if-exists nil))
           (show "open-exists-err" (catch-cond file-error (open f-txt :direction :output :if-exists :error)))

           ;; :if-exists :append and :overwrite
           (with-open-file (out f-txt :direction :output :if-exists :append)
             (write-string "World" out))
           (with-open-file (in f-txt :direction :input)
             (show "file-append-read" (list (file-length in) (read-line in) (listen in))))

           (with-open-file (out f-txt :direction :output :if-exists :overwrite)
             (write-string "h" out))
           (with-open-file (in f-txt :direction :input)
             (show "file-overwrite-read" (read-line in)))

           ;; :if-exists :rename and :rename-and-delete
           (with-open-file (out f-ren :direction :output :if-exists :supersede)
             (write-string "orig" out))
           (with-open-file (out f-ren :direction :output :if-exists :rename)
             (write-string "new" out))
           (let ((has-bak (not (null (probe-file f-ren-bak)))))
             (with-open-file (out f-ren :direction :output :if-exists :rename-and-delete)
               (write-string "new2" out))
             (with-open-file (in f-ren :direction :input)
               (show "file-rename-modes" (list has-bak (read-line in)))))

           ;; :abort t deletes newly created file
           (catch 'abort-file
             (with-open-file (out f-abort :direction :output :if-exists :supersede :if-does-not-exist :create)
               (write-string "temp" out)
               (throw 'abort-file nil)))
           (show "file-abort-deleted" (null (probe-file f-abort)))

           ;; :direction :io with file-position
           (with-open-file (io f-io :direction :io :if-exists :supersede :if-does-not-exist :create)
             (write-string "ABCDEF" io)
             (file-position io 2)
             (write-string "xy" io)
             (file-position io :start)
             (let ((all (read-line io))
                   (len (file-length io)))
               (show "file-io-seek" (list (input-stream-p io) (output-stream-p io) all len))))

           ;; Binary I/O: (unsigned-byte 8) and (signed-byte 8) and (unsigned-byte 16)
           (with-open-file (bout f-bin :direction :output :element-type '(unsigned-byte 8)
                                 :if-exists :supersede)
             (write-byte 0 bout)
             (write-byte 42 bout)
             (write-byte 255 bout))
           (with-open-file (bin f-bin :direction :input :element-type '(unsigned-byte 8))
             (let ((et (stream-element-type bin))
                   (b0 (read-byte bin))
                   (b1 (read-byte bin))
                   (b2 (read-byte bin))
                   (eof (read-byte bin nil :eof))
                   (fl (file-length bin)))
               (show "bin-u8" (list et b0 b1 b2 eof fl))))

           (with-open-file (bin-s8 f-bin :direction :input :element-type '(signed-byte 8))
             (show "bin-s8" (list (stream-element-type bin-s8)
                                  (read-byte bin-s8)
                                  (read-byte bin-s8)
                                  (read-byte bin-s8))))

           (with-open-file (bout16 f-bin :direction :output :element-type '(unsigned-byte 16)
                                   :if-exists :supersede)
             (write-byte 513 bout16)
             (write-byte 65535 bout16))
           (with-open-file (bin16 f-bin :direction :input :element-type '(unsigned-byte 16))
             (show "bin-u16" (list (stream-element-type bin16)
                                   (file-length bin16)
                                   (read-byte bin16)
                                   (read-byte bin16))))

           ;; READ-SEQUENCE and WRITE-SEQUENCE (character + binary, vector/string/list)
           (with-open-file (sout f-txt :direction :output :if-exists :supersede)
             (write-sequence "01234567" sout :start 2 :end 6))
           (let ((dst-str (make-string 6 :initial-element #\.))
                 (dst-lst (list #\. #\. #\. #\.)))
             (with-open-file (sin f-txt :direction :input)
               (let ((n1 (read-sequence dst-str sin :start 1 :end 5)))
                 (file-position sin :start)
                 (let ((n2 (read-sequence dst-lst sin :start 1 :end 3)))
                   (show "seq-char-io" (list n1 dst-str n2 dst-lst))))))

           (with-open-file (bout f-bin :direction :output :element-type '(unsigned-byte 8)
                                 :if-exists :supersede)
             (write-sequence #(10 20 30 40 50) bout :start 1 :end 4))
           (let ((bv (make-array 5 :initial-element 0))
                 (fpv (make-array 5 :fill-pointer 5 :adjustable t :initial-element 0)))
             (with-open-file (bin f-bin :direction :input :element-type '(unsigned-byte 8))
               (let ((n1 (read-sequence bv bin :start 1 :end 4)))
                 (file-position bin :start)
                 (let ((n2 (read-sequence fpv bin :start 0 :end 3)))
                   (show "seq-bin-io" (list n1 (coerce bv 'list) n2
                                          (list (aref fpv 0) (aref fpv 1) (aref fpv 2)
                                                (aref fpv 3) (aref fpv 4)))))))))
      (dolist (p (list f-txt f-bin f-io f-ren f-ren-bak f-abort f-miss))
        (del-if p)))))

(show "ch21-streams-summary" 'PASS)

#!r6rs
(import
  (rnrs base (6))
  (rnrs control (6))
  (rnrs conditions (6))
  (rnrs exceptions (6))
  (rnrs bytevectors (6))
  (rnrs io ports (6))
  (rnrs io simple (6)))

(let-values (((out extract) (open-string-output-port)))
  (define (emit tag val)
    (put-string out tag)
    (put-char out #\:)
    (put-datum out val)
    (put-char out #\newline))

  (define (bv->u8-list bv)
    (let lp ((i (- (bytevector-length bv) 1)) (acc '()))
      (if (< i 0) acc (lp (- i 1) (cons (bytevector-u8-ref bv i) acc)))))

  ;; 1. Codec x EOL x Error-handling (63 combinations)
  (let* ((codecs (list (cons 'latin1 (latin-1-codec))
                       (cons 'utf8   (utf-8-codec))
                       (cons 'utf16  (utf-16-codec))))
         (eols   (list (cons 'none  (eol-style none))
                       (cons 'lf    (eol-style lf))
                       (cons 'cr    (eol-style cr))
                       (cons 'crlf  (eol-style crlf))
                       (cons 'nel   (eol-style nel))
                       (cons 'crnel (eol-style crnel))
                       (cons 'ls    (eol-style ls))))
         (modes  (list (cons 'ignore  (error-handling-mode ignore))
                       (cons 'raise   (error-handling-mode raise))
                       (cons 'replace (error-handling-mode replace)))))
    (for-each
      (lambda (cpair)
        (for-each
          (lambda (epair)
            (for-each
              (lambda (mpair)
                (let* ((cname (car cpair))
                       (codec (cdr cpair))
                       (ename (car epair))
                       (eol   (cdr epair))
                       (mname (car mpair))
                       (mode  (cdr mpair))
                       (tc (make-transcoder codec eol mode))
                       (tag-prefix (string-append
                                     (if (eq? mname 'ignore) "IGN/" "")
                                     (symbol->string cname) "/"
                                     (symbol->string ename) "/"
                                     (symbol->string mname))))
                  ;; Valid roundtrip (note: latin-1 + eol-style ls encodes \n as U+2028 which triggers latin-1 encode error!)
                  (if (and (eq? cname 'latin1) (eq? ename 'ls))
                      (let ((res (guard (e ((i/o-encoding-error? e) 'enc-err))
                                   (string->bytevector "a\nb" tc))))
                        (emit (string-append tag-prefix "/rt-nl")
                              (cond
                                ((eq? res 'enc-err) 'enc-err)
                                ((bytevector? res) (bytevector->string res tc))
                                (else 'unexpected))))
                      (let* ((s "hi\nthere\n")
                             (bv (string->bytevector s tc))
                             (s2 (bytevector->string bv tc))
                             (ok-bv (if (eq? ename 'none)
                                        (string=? s2 s)
                                        (string=? s2 s)))
                             ;; Also test transcoded bv ports
                             (ok-port
                               (let-values (((bp bex) (open-bytevector-output-port tc)))
                                 (put-string bp s)
                                 (let* ((raw (bex))
                                        (ip (open-bytevector-input-port raw tc))
                                        (s3 (get-string-all ip)))
                                   (close-port ip)
                                   (close-port bp)
                                   (and (bytevector=? raw bv) (string=? s3 s))))))
                        (emit (string-append tag-prefix "/rt")
                              (and ok-bv ok-port))))

                  ;; Malformed / unencodable input per codec
                  (cond
                    ((eq? cname 'utf8)
                     (let* ((bad #vu8(65 #xff #x80 66 #xc3 40 67))
                            (res (guard (e ((i/o-decoding-error? e) 'decode-err))
                                   (bytevector->string bad tc))))
                       (emit (string-append tag-prefix "/bad")
                             (cond
                               ((eq? mname 'raise) (eq? res 'decode-err))
                               ((eq? mname 'ignore) (string=? res "AB@C"))
                               ((eq? mname 'replace)
                                (string=? res (string #\A (integer->char #xFFFD) (integer->char #xFFFD) #\B (integer->char #xFFFD) #\@ #\C)))))))
                    ((eq? cname 'utf16)
                     (let* ((bad #vu8(#xfe #xff 0 65 #xdc 0 0 66))
                            (res (guard (e ((i/o-decoding-error? e) 'decode-err))
                                   (bytevector->string bad tc))))
                       (emit (string-append tag-prefix "/bad")
                             (cond
                               ((eq? mname 'raise) (eq? res 'decode-err))
                               ((eq? mname 'ignore) (string=? res "AB"))
                               ((eq? mname 'replace)
                                (string=? res (string #\A (integer->char #xFFFD) #\B)))))))
                    ((eq? cname 'latin1)
                     (let* ((res (guard (e ((i/o-encoding-error? e)
                                            (list 'enc-err (char=? (i/o-encoding-error-char e) (integer->char #x03BB)))))
                                   (let-values (((bp bex) (open-bytevector-output-port tc)))
                                     (put-string bp (string #\A (integer->char #x03BB) #\B))
                                     (bex)))))
                       (emit (string-append tag-prefix "/bad")
                             (cond
                               ((eq? mname 'raise) (equal? res '(enc-err #t)))
                               ((eq? mname 'ignore) (equal? res #vu8(65 66)))
                               ((eq? mname 'replace) (equal? res #vu8(65 63 66))))))))))
              modes))
          eols))
      codecs))

  ;; 2. EOL normalization across all 7 styles (input CR, CRLF, LF, NEL, CRNEL, LS, trailing CR)
  (let ((raw (string->bytevector "a\r\nb\rc\nd\x0085;e\x2028;f\r"
                                 (make-transcoder (utf-8-codec) (eol-style none)))))
    (for-each
      (lambda (epair)
        (let* ((tc (make-transcoder (utf-8-codec) (cdr epair)))
               (p (open-bytevector-input-port raw tc))
               (s (get-string-all p)))
          (close-port p)
          (emit (string-append "eol-norm/" (symbol->string (car epair)))
                (if (eq? (car epair) 'none)
                    (string-length s)
                    (string=? s "a\nb\nc\nd\ne\nf\n")))))
      (list (cons 'none  (eol-style none))
            (cons 'lf    (eol-style lf))
            (cons 'cr    (eol-style cr))
            (cons 'crlf  (eol-style crlf))
            (cons 'nel   (eol-style nel))
            (cons 'crnel (eol-style crnel))
            (cons 'ls    (eol-style ls)))))

  ;; 3. UTF-16 BOM / non-ASCII / surrogate pair roundtrip
  (let* ((tc16 (make-transcoder (utf-16-codec) (eol-style lf) (error-handling-mode raise)))
         (s (string #\A (integer->char #x03BB) (integer->char #x1F600) #\newline #\B))
         (bv-be (string->bytevector s tc16))
         (bv-le #vu8(#xff #xfe 65 0 #xbb #x03 #x3d #xd8 #x00 #xde 10 0 66 0)))
    (emit "utf16/empty" (bytevector=? (string->bytevector "" tc16) #vu8()))
    (emit "utf16/be-rt" (string=? (bytevector->string bv-be tc16) s))
    (emit "utf16/le-rt" (string=? (bytevector->string bv-le tc16) s))
    (let-values (((bp bex) (open-bytevector-output-port tc16)))
      (put-string bp "")
      (let ((empty-out (bex)))
        (put-char bp #\A)
        (let ((part1 (bex)))
          (put-char bp #\B)
          (let ((part2 (bex)))
            (emit "utf16/stream-bom"
                  (list (bytevector=? empty-out #vu8())
                        (bytevector=? part1 #vu8(#xfe #xff 0 65))
                        (bytevector=? part2 #vu8(0 66)))))))))

  ;; 4. Bytevector & String ports, get/put ops, position, transcoded-port, call-with-port
  (let ((bp (open-bytevector-input-port #vu8(10 20 30 40 50))))
    (emit "bv/pred" (list (port? bp) (binary-port? bp) (textual-port? bp)
                          (input-port? bp) (output-port? bp) (port-transcoder bp)
                          (vector? bp) (procedure? bp)))
    (emit "bv/pos0" (list (port-has-port-position? bp) (port-position bp)))
    (emit "bv/look" (list (lookahead-u8 bp) (port-position bp) (get-u8 bp) (port-position bp)))
    (let ((buf (make-bytevector 4 99)))
      (emit "bv/n!" (list (get-bytevector-n! bp buf 1 2) (bytevector-u8-ref buf 1) (bytevector-u8-ref buf 2))))
    (when (port-has-set-port-position!? bp)
      (set-port-position! bp 1)
      (emit "bv/seek" (list (port-position bp) (bv->u8-list (get-bytevector-all bp)))))
    (emit "bv/eof" (list (port-eof? bp) (eof-object? (get-u8 bp))
                         (bytevector=? (get-bytevector-n bp 0) #vu8())
                         (eof-object? (get-bytevector-some bp))
                         (eof-object? (get-bytevector-all bp))))
    (close-port bp)
    (close-port bp) ; idempotent
    (emit "bv/closed-err" (guard (e (else #t)) (get-u8 bp) #f)))

  (let-values (((bp bex) (open-bytevector-output-port)))
    (put-u8 bp 1)
    (put-bytevector bp #vu8(2 3 4 5) 1 2)
    (emit "bvout/extract" (bv->u8-list (bex)))
    (put-bytevector bp #vu8(7 8))
    (emit "bvout/reset" (bv->u8-list (bex)))
    (close-port bp))

  (let ((sp (open-string-input-port "line1\nline2\nlast")))
    (emit "str/line1" (get-line sp))
    (emit "str/peek" (list (lookahead-char sp) (get-string-n sp 3) (get-line sp) (get-line sp) (eof-object? (get-line sp))))
    (emit "str/seek"
          (if (port-has-set-port-position!? sp)
              (begin
                (set-port-position! sp 6)
                (and (= (port-position sp) 6) (string=? (get-line sp) "line2")))
              #t))
    (close-port sp))

  (let* ((bp (open-bytevector-input-port (string->bytevector "abc\ndef" (make-transcoder (utf-8-codec)))))
         (tp (transcoded-port bp (make-transcoder (utf-8-codec) (eol-style lf)))))
    (emit "tp/closed-bp" (guard (e (else #t)) (get-u8 bp) #f))
    (emit "tp/read" (list (textual-port? tp) (binary-port? tp)
                          (eq? (transcoder-codec (port-transcoder tp)) (utf-8-codec))
                          (get-line tp) (get-line tp) (eof-object? (get-char tp))))
    (close-port tp))

  (emit "call-with-port"
        (call-with-values
          (lambda ()
            (call-with-port (open-string-input-port "xyz")
              (lambda (p) (values (get-string-all p) (output-port? p)))))
          list))

  ;; 5. Custom binary ports (input, output with partial writes, input/output)
  (let* ((src #vu8(1 2 3 4 5))
         (idx 0)
         (closed? #f)
         (p (make-custom-binary-input-port
              "custom-bin-in"
              (lambda (bv start count)
                (if (>= idx (bytevector-length src))
                    0
                    (begin
                      ;; return 1 byte at a time to exercise retry loops
                      (bytevector-u8-set! bv start (bytevector-u8-ref src idx))
                      (set! idx (+ idx 1))
                      1)))
              (lambda () idx)
              (lambda (np) (set! idx np))
              (lambda () (set! closed? #t)))))
    (emit "cbin-in"
          (list (get-u8 p)
                (bv->u8-list (get-bytevector-n p 3))
                (port-position p)
                (begin (set-port-position! p 2) (bv->u8-list (get-bytevector-all p)))
                (eof-object? (get-u8 p))
                (begin (close-port p) closed?))))

  (let* ((acc '())
         (closed? #f)
         (p (make-custom-binary-output-port
              "custom-bin-out"
              (lambda (bv start count)
                ;; partial write: write at most 2 bytes per call
                (let ((n (if (> count 2) 2 count)))
                  (do ((i 0 (+ i 1)))
                      ((= i n))
                    (set! acc (cons (bytevector-u8-ref bv (+ start i)) acc)))
                  n))
              #f #f
              (lambda () (set! closed? #t)))))
    (put-bytevector p #vu8(10 20 30 40 50))
    (flush-output-port p)
    (close-port p)
    (emit "cbin-out" (list (reverse acc) closed?)))

  (let* ((q '())
         (p (make-custom-binary-input/output-port
              "custom-bin-io"
              (lambda (bv start count)
                (if (null? q)
                    0
                    (begin
                      (bytevector-u8-set! bv start (car q))
                      (set! q (cdr q))
                      1)))
              (lambda (bv start count)
                (do ((i 0 (+ i 1)))
                    ((= i count))
                  (set! q (append q (list (bytevector-u8-ref bv (+ start i))))))
                count)
              #f #f #f)))
    (put-u8 p 65)
    (put-bytevector p #vu8(66 67))
    (let ((tp (transcoded-port p (make-transcoder (utf-8-codec)))))
      (put-string tp "DE")
      (emit "cbin-io" (list (input-port? tp) (output-port? tp) (get-string-all tp)))))

  ;; Custom textual output port & empty custom textual input port
  (let* ((chunks '())
         (po (make-custom-textual-output-port
               "custom-txt-out"
               (lambda (s start count)
                 (let ((n (if (> count 3) 3 count)))
                   (set! chunks (cons (substring s start (+ start n)) chunks))
                   n))
               #f #f #f))
         (pi (make-custom-textual-input-port "custom-txt-in" (lambda (s start count) 0) #f #f #f)))
    (put-string po "abcdefgh")
    (close-port po)
    (emit "ctxt" (list (apply string-append (reverse chunks))
                       (eof-object? (get-char pi)))))

  ;; 6. get-datum / put-datum + (rnrs io simple)
  (let ((sp (open-string-input-port
              "#!r6rs ; header\n #| outer #| inner |# |# #; (ignored 1 2) [1 2 . 3] #(a b) #vu8(1 255) \"x\\n\\\"y\\\\z\\x41;\" (#\\space #\\newline #\\x3bb) 'q `(,x ,@y) FooBar")))
    (let lp ((acc '()))
      (let ((d (get-datum sp)))
        (if (eof-object? d)
            (emit "get-datum" (reverse acc))
            (lp (cons d acc))))))

  (let-values (((p ex) (open-string-output-port)))
    (put-datum p '((1 . 2) #("hi\n" #\tab #\x3bb) #vu8(0 42)))
    (put-char p #\|)
    (display '("ab" #\c 42) p)
    (newline p)
    (write "ef" p)
    (emit "simple-out" (ex)))

  (emit "lex-errs"
        (map (lambda (src)
               (guard (e ((and (lexical-violation? e) (i/o-read-error? e)) 'lex-ok)
                         (else 'other-err))
                 (get-datum (open-string-input-port src))))
             '("(1 . 2 3)" "[1)" "\"unterminated" "#tfoo" "#vu8(256)")))

  (emit "misc"
        (list (eof-object? (eof-object))
              (vector? (eof-object))
              (buffer-mode? (buffer-mode none))
              (buffer-mode? (buffer-mode line))
              (buffer-mode? (buffer-mode block))
              (buffer-mode? 'other)
              (eq? (eof-object) (eof-object))))

  (extract))

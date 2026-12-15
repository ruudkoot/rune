;;; Ports and I/O procedures for R7RS (scheme base).
;;; Supports in-memory string/bytevector ports as well as native core EPorts
;;; (stdin/stdout/stderr and file ports from `(rscheme file)`).

(define %eof-obj (core:vector %opaque-tag 'eof))

(define (eof-object) %eof-obj)

(define (eof-object? x)
  (or (core:eof-object? x)
      (eq? x %eof-obj)))

;;; In-memory port vector layout:
;;; 0: %opaque-tag
;;; 1: 'port
;;; 2: (lambda () #f)  ; unique identity under equal?
;;; 3: dir             ; 'input | 'output
;;; 4: mode            ; 'textual | 'binary
;;; 5: subtype         ; 'string | 'bytevector
;;; 6: open?           ; boolean
;;; 7: data            ; string / bytevector / buffer
;;; 8: pos             ; integer cursor or length written
;;; 9: limit           ; integer length (inputs) or capacity (outputs)

(define (%make-port dir mode subtype open? data pos limit)
  (%opaque-make 'port (lambda () #f) dir mode subtype open? data pos limit))

(define (%mem-port? x)
  (%opaque-is? x 'port))

(define (%native-port? x)
  (core:port? x))

(define (port? x)
  (or (%mem-port? x) (core:port? x)))

(define (input-port? x)
  (or (and (%mem-port? x) (eq? (core:vector-ref x 3) 'input))
      (core:input-port? x)))

(define (output-port? x)
  (or (and (%mem-port? x) (eq? (core:vector-ref x 3) 'output))
      (core:output-port? x)))

(define (textual-port? x)
  (or (and (%mem-port? x) (eq? (core:vector-ref x 4) 'textual))
      (core:textual-port? x)))

(define (binary-port? x)
  (or (and (%mem-port? x) (eq? (core:vector-ref x 4) 'binary))
      (core:binary-port? x)))

(define (input-port-open? p)
  (cond
    ((%mem-port? p)
     (and (eq? (core:vector-ref p 3) 'input)
          (core:vector-ref p 6)))
    ((core:port? p) (core:input-port-open? p))
    (else (error "input-port-open?: expected port" p))))

(define (output-port-open? p)
  (cond
    ((%mem-port? p)
     (and (eq? (core:vector-ref p 3) 'output)
          (core:vector-ref p 6)))
    ((core:port? p) (core:output-port-open? p))
    (else (error "output-port-open?: expected port" p))))

(define (close-port p)
  (cond
    ((%mem-port? p)
     (core:vector-set! p 6 #f)
     (if #f #f))
    ((core:port? p) (core:close-port p))
    (else (error "close-port: expected port" p))))

(define (close-input-port p)
  (cond
    ((%mem-port? p)
     (if (eq? (core:vector-ref p 3) 'input)
         (close-port p)
         (error "close-input-port: expected input port" p)))
    ((core:input-port? p) (core:close-input-port p))
    (else (error "close-input-port: expected input port" p))))

(define (close-output-port p)
  (cond
    ((%mem-port? p)
     (if (eq? (core:vector-ref p 3) 'output)
         (close-port p)
         (error "close-output-port: expected output port" p)))
    ((core:output-port? p) (core:close-output-port p))
    (else (error "close-output-port: expected output port" p))))

(define (call-with-port port proc)
  (if (not (port? port))
      (error "call-with-port: expected port" port)
      (if (not (procedure? proc))
          (error "call-with-port: expected procedure" proc)
          (call-with-values
           (lambda () (proc port))
           (lambda results
             (close-port port)
             (apply values results))))))

;;; ---- String and bytevector port constructors ----

(define (open-input-string str)
  (if (not (string? str))
      (error "open-input-string: expected string" str)
      (let ((copy (string-copy str)))
        (%make-port 'input 'textual 'string #t copy 0 (string-length copy)))))

(define (open-output-string)
  (%make-port 'output 'textual 'string #t (make-string 16) 0 16))

(define (get-output-string port)
  (if (and (%mem-port? port)
           (eq? (core:vector-ref port 3) 'output)
           (eq? (core:vector-ref port 4) 'textual)
           (eq? (core:vector-ref port 5) 'string))
      (substring (core:vector-ref port 7) 0 (core:vector-ref port 8))
      (error "get-output-string: expected string output port" port)))

(define (open-input-bytevector bv)
  (if (not (bytevector? bv))
      (error "open-input-bytevector: expected bytevector" bv)
      (let ((copy (bytevector-copy bv)))
        (%make-port 'input 'binary 'bytevector #t copy 0 (bytevector-length copy)))))

(define (open-output-bytevector)
  (%make-port 'output 'binary 'bytevector #t (make-bytevector 16) 0 16))

(define (get-output-bytevector port)
  (if (and (%mem-port? port)
           (eq? (core:vector-ref port 3) 'output)
           (eq? (core:vector-ref port 4) 'binary)
           (eq? (core:vector-ref port 5) 'bytevector))
      (bytevector-copy (core:vector-ref port 7) 0 (core:vector-ref port 8))
      (error "get-output-bytevector: expected bytevector output port" port)))

;;; ---- Standard port parameters ----

(define current-input-port (make-parameter (core:current-input-port)))
(define current-output-port (make-parameter (core:current-output-port)))
(define current-error-port (make-parameter (core:current-error-port)))

;;; ---- Port validation helpers ----

(define (%get-opt-port who rest default-param)
  (cond
    ((null? rest) (default-param))
    ((null? (cdr rest)) (car rest))
    (else (error (string-append who ": too many arguments") rest))))

(define (%ensure-open-textual-input who p)
  (if (not (and (input-port? p) (textual-port? p)))
      (error (string-append who ": expected textual input port") p)
      (if (not (input-port-open? p))
          (error (string-append who ": port is closed") p)
          p)))

(define (%ensure-open-textual-output who p)
  (if (not (and (output-port? p) (textual-port? p)))
      (error (string-append who ": expected textual output port") p)
      (if (not (output-port-open? p))
          (error (string-append who ": port is closed") p)
          p)))

(define (%ensure-open-binary-input who p)
  (if (not (and (input-port? p) (binary-port? p)))
      (error (string-append who ": expected binary input port") p)
      (if (not (input-port-open? p))
          (error (string-append who ": port is closed") p)
          p)))

(define (%ensure-open-binary-output who p)
  (if (not (and (output-port? p) (binary-port? p)))
      (error (string-append who ": expected binary output port") p)
      (if (not (output-port-open? p))
          (error (string-append who ": port is closed") p)
          p)))

;;; ---- Textual input ----

(define (read-char . rest)
  (let ((p (%ensure-open-textual-input "read-char" (%get-opt-port "read-char" rest current-input-port))))
    (if (%mem-port? p)
        (let ((pos (core:vector-ref p 8))
              (lim (core:vector-ref p 9)))
          (if (>= pos lim)
              %eof-obj
              (let ((ch (string-ref (core:vector-ref p 7) pos)))
                (core:vector-set! p 8 (+ pos 1))
                ch)))
        (let ((ch (core:read-char p)))
          (if (core:eof-object? ch) %eof-obj ch)))))

(define (peek-char . rest)
  (let ((p (%ensure-open-textual-input "peek-char" (%get-opt-port "peek-char" rest current-input-port))))
    (if (%mem-port? p)
        (let ((pos (core:vector-ref p 8))
              (lim (core:vector-ref p 9)))
          (if (>= pos lim)
              %eof-obj
              (string-ref (core:vector-ref p 7) pos)))
        (let ((ch (core:peek-char p)))
          (if (core:eof-object? ch) %eof-obj ch)))))

(define (char-ready? . rest)
  (let ((p (%get-opt-port "char-ready?" rest current-input-port)))
    (if (not (and (input-port? p) (textual-port? p)))
        (error "char-ready?: expected textual input port" p)
        (if (%mem-port? p)
            #t
            (core:char-ready? p)))))

(define (read-line . rest)
  (let ((p (%ensure-open-textual-input "read-line" (%get-opt-port "read-line" rest current-input-port))))
    (if (%mem-port? p)
        (let ((s (core:vector-ref p 7))
              (pos (core:vector-ref p 8))
              (lim (core:vector-ref p 9)))
          (if (>= pos lim)
              %eof-obj
              (let loop ((i pos))
                (if (>= i lim)
                    (begin
                      (core:vector-set! p 8 lim)
                      (substring s pos lim))
                    (let ((c (string-ref s i)))
                      (cond
                        ((char=? c #\newline)
                         (core:vector-set! p 8 (+ i 1))
                         (substring s pos i))
                        ((char=? c #\return)
                         (let ((next-pos (if (and (< (+ i 1) lim)
                                                  (char=? (string-ref s (+ i 1)) #\newline))
                                             (+ i 2)
                                             (+ i 1))))
                           (core:vector-set! p 8 next-pos)
                           (substring s pos i)))
                        (else (loop (+ i 1)))))))))
        (let ((first (core:read-char p)))
          (if (core:eof-object? first)
              %eof-obj
              (let loop ((ch first) (acc '()))
                (cond
                  ((core:eof-object? ch)
                   (list->string (reverse acc)))
                  ((char=? ch #\newline)
                   (list->string (reverse acc)))
                  ((char=? ch #\return)
                   (let ((nxt (core:peek-char p)))
                     (if (and (char? nxt) (char=? nxt #\newline))
                         (core:read-char p)
                         #f)
                     (list->string (reverse acc))))
                  (else
                   (loop (core:read-char p) (cons ch acc))))))))))

(define (read-string k . rest)
  (if (not (and (exact-integer? k) (>= k 0)))
      (error "read-string: expected non-negative exact integer" k)
      (let ((p (%ensure-open-textual-input "read-string" (%get-opt-port "read-string" rest current-input-port))))
        (if (%mem-port? p)
            (let ((s (core:vector-ref p 7))
                  (pos (core:vector-ref p 8))
                  (lim (core:vector-ref p 9)))
              (cond
                ((= k 0) "")
                ((>= pos lim) %eof-obj)
                (else
                 (let ((end (let ((t (+ pos k))) (if (< t lim) t lim))))
                   (core:vector-set! p 8 end)
                   (substring s pos end)))))
            (if (= k 0)
                ""
                (let ((first (core:read-char p)))
                  (if (core:eof-object? first)
                      %eof-obj
                      (let loop ((n 1) (acc (list first)))
                        (if (= n k)
                            (list->string (reverse acc))
                            (let ((ch (core:read-char p)))
                              (if (core:eof-object? ch)
                                  (list->string (reverse acc))
                                  (loop (+ n 1) (cons ch acc)))))))))))))

;;; ---- Binary input ----

(define (read-u8 . rest)
  (let ((p (%ensure-open-binary-input "read-u8" (%get-opt-port "read-u8" rest current-input-port))))
    (if (%mem-port? p)
        (let ((pos (core:vector-ref p 8))
              (lim (core:vector-ref p 9)))
          (if (>= pos lim)
              %eof-obj
              (let ((b (bytevector-u8-ref (core:vector-ref p 7) pos)))
                (core:vector-set! p 8 (+ pos 1))
                b)))
        (let ((b (core:read-u8 p)))
          (if (core:eof-object? b) %eof-obj b)))))

(define (peek-u8 . rest)
  (let ((p (%ensure-open-binary-input "peek-u8" (%get-opt-port "peek-u8" rest current-input-port))))
    (if (%mem-port? p)
        (let ((pos (core:vector-ref p 8))
              (lim (core:vector-ref p 9)))
          (if (>= pos lim)
              %eof-obj
              (bytevector-u8-ref (core:vector-ref p 7) pos)))
        (let ((b (core:peek-u8 p)))
          (if (core:eof-object? b) %eof-obj b)))))

(define (u8-ready? . rest)
  (let ((p (%get-opt-port "u8-ready?" rest current-input-port)))
    (if (not (and (input-port? p) (binary-port? p)))
        (error "u8-ready?: expected binary input port" p)
        (if (%mem-port? p)
            #t
            (core:u8-ready? p)))))

(define (read-bytevector k . rest)
  (if (not (and (exact-integer? k) (>= k 0)))
      (error "read-bytevector: expected non-negative exact integer" k)
      (let ((p (%ensure-open-binary-input "read-bytevector" (%get-opt-port "read-bytevector" rest current-input-port))))
        (if (%mem-port? p)
            (let ((bv (core:vector-ref p 7))
                  (pos (core:vector-ref p 8))
                  (lim (core:vector-ref p 9)))
              (cond
                ((= k 0) (make-bytevector 0))
                ((>= pos lim) %eof-obj)
                (else
                 (let ((end (let ((t (+ pos k))) (if (< t lim) t lim))))
                   (core:vector-set! p 8 end)
                   (bytevector-copy bv pos end)))))
            (if (= k 0)
                (make-bytevector 0)
                (let ((first (core:read-u8 p)))
                  (if (core:eof-object? first)
                      %eof-obj
                      (let ((buf (make-bytevector k)))
                        (bytevector-u8-set! buf 0 first)
                        (let loop ((i 1))
                          (if (= i k)
                              buf
                              (let ((b (core:read-u8 p)))
                                (if (core:eof-object? b)
                                    (bytevector-copy buf 0 i)
                                    (begin
                                      (bytevector-u8-set! buf i b)
                                      (loop (+ i 1)))))))))))))))

(define (read-bytevector! bv . rest)
  (if (not (bytevector? bv))
      (error "read-bytevector!: expected bytevector" bv)
      (let* ((p (%ensure-open-binary-input "read-bytevector!"
                  (if (null? rest) (current-input-port) (car rest))))
             (slice-args (if (null? rest) '() (cdr rest)))
             (bv-len (bytevector-length bv)))
        (call-with-values
         (lambda () (%check-slice "read-bytevector!" bv-len slice-args))
         (lambda (start end)
           (let ((want (- end start)))
             (if (= want 0)
                 0
                 (if (%mem-port? p)
                     (let ((src (core:vector-ref p 7))
                           (pos (core:vector-ref p 8))
                           (lim (core:vector-ref p 9)))
                       (if (>= pos lim)
                           %eof-obj
                           (let* ((avail (- lim pos))
                                  (count (if (< want avail) want avail)))
                             (bytevector-copy! bv start src pos (+ pos count))
                             (core:vector-set! p 8 (+ pos count))
                             count)))
                     (let ((first (core:read-u8 p)))
                       (if (core:eof-object? first)
                           %eof-obj
                           (begin
                             (bytevector-u8-set! bv start first)
                             (let loop ((i (+ start 1)))
                               (if (= i end)
                                   want
                                   (let ((b (core:read-u8 p)))
                                     (if (core:eof-object? b)
                                         (- i start)
                                         (begin
                                           (bytevector-u8-set! bv i b)
                                           (loop (+ i 1))))))))))))))))))

;;; ---- Textual output ----

(define (%ensure-string-cap! p needed)
  (let ((cap (core:vector-ref p 9)))
    (if (<= needed cap)
        (if #f #f)
        (let loop ((new-cap (* cap 2)))
          (if (>= new-cap needed)
              (let ((new-buf (make-string new-cap))
                    (old-buf (core:vector-ref p 7))
                    (used (core:vector-ref p 8)))
                (string-copy! new-buf 0 old-buf 0 used)
                (core:vector-set! p 7 new-buf)
                (core:vector-set! p 9 new-cap))
              (loop (* new-cap 2)))))))

(define (write-char ch . rest)
  (if (not (char? ch))
      (error "write-char: expected char" ch)
      (let ((p (%ensure-open-textual-output "write-char" (%get-opt-port "write-char" rest current-output-port))))
        (if (%mem-port? p)
            (let ((pos (core:vector-ref p 8)))
              (%ensure-string-cap! p (+ pos 1))
              (string-set! (core:vector-ref p 7) pos ch)
              (core:vector-set! p 8 (+ pos 1))
              (if #f #f))
            (core:write-char ch p)))))

(define (write-string str . rest)
  (if (not (string? str))
      (error "write-string: expected string" str)
      (let* ((p (%ensure-open-textual-output "write-string"
                  (if (null? rest) (current-output-port) (car rest))))
             (slice-args (if (null? rest) '() (cdr rest)))
             (len (string-length str)))
        (call-with-values
         (lambda () (%check-slice "write-string" len slice-args))
         (lambda (start end)
           (if (%mem-port? p)
               (let ((count (- end start))
                     (pos (core:vector-ref p 8)))
                 (%ensure-string-cap! p (+ pos count))
                 (string-copy! (core:vector-ref p 7) pos str start end)
                 (core:vector-set! p 8 (+ pos count))
                 (if #f #f))
               (let loop ((i start))
                 (if (= i end)
                     (if #f #f)
                     (begin
                       (core:write-char (string-ref str i) p)
                       (loop (+ i 1)))))))))))

(define (newline . rest)
  (let ((p (%ensure-open-textual-output "newline" (%get-opt-port "newline" rest current-output-port))))
    (write-char #\newline p)))

;;; ---- Binary output ----

(define (%ensure-bv-cap! p needed)
  (let ((cap (core:vector-ref p 9)))
    (if (<= needed cap)
        (if #f #f)
        (let loop ((new-cap (* cap 2)))
          (if (>= new-cap needed)
              (let ((new-buf (make-bytevector new-cap))
                    (old-buf (core:vector-ref p 7))
                    (used (core:vector-ref p 8)))
                (bytevector-copy! new-buf 0 old-buf 0 used)
                (core:vector-set! p 7 new-buf)
                (core:vector-set! p 9 new-cap))
              (loop (* new-cap 2)))))))

(define (write-u8 byte . rest)
  (if (not (and (exact-integer? byte) (<= 0 byte) (<= byte 255)))
      (error "write-u8: expected byte (0..255)" byte)
      (let ((p (%ensure-open-binary-output "write-u8" (%get-opt-port "write-u8" rest current-output-port))))
        (if (%mem-port? p)
            (let ((pos (core:vector-ref p 8)))
              (%ensure-bv-cap! p (+ pos 1))
              (bytevector-u8-set! (core:vector-ref p 7) pos byte)
              (core:vector-set! p 8 (+ pos 1))
              (if #f #f))
            (core:write-u8 byte p)))))

(define (write-bytevector bv . rest)
  (if (not (bytevector? bv))
      (error "write-bytevector: expected bytevector" bv)
      (let* ((p (%ensure-open-binary-output "write-bytevector"
                  (if (null? rest) (current-output-port) (car rest))))
             (slice-args (if (null? rest) '() (cdr rest)))
             (len (bytevector-length bv)))
        (call-with-values
         (lambda () (%check-slice "write-bytevector" len slice-args))
         (lambda (start end)
           (if (%mem-port? p)
               (let ((count (- end start))
                     (pos (core:vector-ref p 8)))
                 (%ensure-bv-cap! p (+ pos count))
                 (bytevector-copy! (core:vector-ref p 7) pos bv start end)
                 (core:vector-set! p 8 (+ pos count))
                 (if #f #f))
               (let loop ((i start))
                 (if (= i end)
                     (if #f #f)
                     (begin
                       (core:write-u8 (bytevector-u8-ref bv i) p)
                       (loop (+ i 1)))))))))))

(define (flush-output-port . rest)
  (let ((p (%get-opt-port "flush-output-port" rest current-output-port)))
    (if (not (output-port? p))
        (error "flush-output-port: expected output port" p)
        (if (%mem-port? p)
            (if #f #f)
            (core:flush-output-port p)))))

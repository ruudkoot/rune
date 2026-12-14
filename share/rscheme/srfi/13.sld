(define-library (srfi 13)
  (import (rename (scheme base)
                  (string-map %r5rs-string-map)
                  (string-for-each %r5rs-string-for-each))
          (except (scheme char) string-upcase string-downcase)
          (scheme case-lambda)
          (srfi 14))
  (export
    let-string-start+end
    string-null? string-every string-any
    make-string string string-tabulate
    string->list reverse-list->string string-join
    string-length string-ref string-copy substring/shared string-copy!
    string-take string-take-right string-drop string-drop-right
    string-pad string-pad-right string-trim string-trim-right string-trim-both
    string-set! string-fill!
    string-compare string-compare-ci
    string= string<> string< string> string<= string>=
    string-ci= string-ci<> string-ci< string-ci> string-ci<= string-ci>=
    string-hash string-hash-ci
    string-prefix-length string-prefix-length-ci
    string-suffix-length string-suffix-length-ci
    string-prefix? string-prefix-ci? string-suffix? string-suffix-ci?
    string-index string-index-right string-skip string-skip-right string-count
    string-contains string-contains-ci
    string-titlecase string-titlecase!
    string-upcase string-upcase! string-downcase string-downcase!
    string-reverse string-reverse!
    string-append string-concatenate string-concatenate/shared
    string-append/shared string-concatenate-reverse string-concatenate-reverse/shared
    string-map string-map! string-fold string-fold-right
    string-unfold string-unfold-right
    string-for-each string-for-each-index
    xsubstring string-xcopy!
    string-replace string-tokenize
    string-filter string-delete
    string-parse-start+end string-parse-final-start+end
    check-substring-spec substring-spec-ok?
    make-kmp-restart-vector kmp-step string-kmp-partial-search)
  (begin
    (define %srfi-error error)
    (define (%char-titlecase c)
      (cond
        ((char=? c #\x01C6) #\x01C5) ; ǆ -> ǅ
        ((char=? c #\x01F3) #\x01F2) ; ǳ -> ǲ
        ((char=? c #\x01C9) #\x01C8) ; ǉ -> ǈ
        ((char=? c #\x01CC) #\x01CB) ; ǌ -> ǋ
        (else (char-upcase c)))))
  (include "srfi-13.scm"))

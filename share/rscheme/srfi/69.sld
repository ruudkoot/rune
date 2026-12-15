(define-library (srfi 69)
  (import (scheme base)
          (scheme char)
          (scheme complex)
          (scheme inexact))
  (export
    make-hash-table hash-table? alist->hash-table
    hash-table-equivalence-function hash-table-hash-function
    hash-table-ref hash-table-ref/default
    hash-table-set! hash-table-delete! hash-table-exists?
    hash-table-update! hash-table-update!/default
    hash-table-size hash-table-keys hash-table-values
    hash-table-walk hash-table-fold hash-table->alist
    hash-table-copy hash-table-merge!
    hash string-hash string-ci-hash hash-by-identity)
  (begin
    (define %srfi-error error)
    (define %exact exact)
    (define %quotient quotient)
    (define %modulo modulo)
    (define %string-foldcase string-foldcase)
    (define-record-type <hash-table-69>
      (%make-ht69 equiv hash-fn size buckets)
      hash-table?
      (equiv %ht-equiv)
      (hash-fn %ht-hash-fn)
      (size %ht-size %ht-set-size!)
      (buckets %ht-buckets %ht-set-buckets!)))
  (include "srfi-69.scm"))

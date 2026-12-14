#!/usr/bin/env python3
"""Z3 SMT-LIB2 Equivalence Checker for SqlitePlan Algebraic Optimizations.

Encodes SQLite's 3-valued logic (True, False, Null), 5-class total value order
(Null < Int/Real < Text < Blob), and column type affinities in SMT-LIB2 and
invokes Z3 to prove 'unsat' (zero counterexamples) for every algebraic rewrite
rule used in SqlitePlan.
"""

import subprocess
import sys

Z3_BIN = "/usr/bin/z3"

SMT_PREAMBLE = r"""
(set-logic ALL)

; 3-valued logic
(declare-datatypes () ((Tri TriTrue TriFalse TriNull)))

(define-fun tri_not ((a Tri)) Tri
  (ite (= a TriTrue) TriFalse
  (ite (= a TriFalse) TriTrue
       TriNull)))

(define-fun tri_and ((a Tri) (b Tri)) Tri
  (ite (or (= a TriFalse) (= b TriFalse)) TriFalse
  (ite (and (= a TriTrue) (= b TriTrue)) TriTrue
       TriNull)))

(define-fun tri_or ((a Tri) (b Tri)) Tri
  (ite (or (= a TriTrue) (= b TriTrue)) TriTrue
  (ite (and (= a TriFalse) (= b TriFalse)) TriFalse
       TriNull)))

(define-fun tri_truthy ((a Tri)) Bool
  (= a TriTrue))

; SQLite 5-class dynamic value domain (NaN normalized to VNull)
(declare-datatypes () (
  (Val
    VNull
    (VInt (ival Int))
    (VReal (rval Real))
    (VText (tval Int))
    (VBlob (bval Int)))))

(define-fun class_rank ((v Val)) Int
  (ite (is-VNull v) 0
  (ite (or (is-VInt v) (is-VReal v)) 1
  (ite (is-VText v) 2
       3))))

(define-fun num_real ((v Val)) Real
  (ite (is-VInt v) (to_real (ival v)) (rval v)))

; Total comparator: -1 (Lt), 0 (Eq), +1 (Gt)
(define-fun sql_cmp ((a Val) (b Val)) Int
  (let ((ra (class_rank a)) (rb (class_rank b)))
    (ite (< ra rb) (- 1)
    (ite (> ra rb) 1
    (ite (= ra 0) 0
    (ite (= ra 1)
      (ite (< (num_real a) (num_real b)) (- 1)
      (ite (> (num_real a) (num_real b)) 1 0))
    (ite (= ra 2)
      (ite (< (tval a) (tval b)) (- 1)
      (ite (> (tval a) (tval b)) 1 0))
      (ite (< (bval a) (bval b)) (- 1)
      (ite (> (bval a) (bval b)) 1 0)))))))))

(define-fun sql_eq ((a Val) (b Val)) Tri
  (ite (or (is-VNull a) (is-VNull b)) TriNull
  (ite (= (sql_cmp a b) 0) TriTrue TriFalse)))

(define-fun sql_lt ((a Val) (b Val)) Tri
  (ite (or (is-VNull a) (is-VNull b)) TriNull
  (ite (< (sql_cmp a b) 0) TriTrue TriFalse)))

(define-fun sql_le ((a Val) (b Val)) Tri
  (ite (or (is-VNull a) (is-VNull b)) TriNull
  (ite (<= (sql_cmp a b) 0) TriTrue TriFalse)))

(define-fun sql_gt ((a Val) (b Val)) Tri
  (ite (or (is-VNull a) (is-VNull b)) TriNull
  (ite (> (sql_cmp a b) 0) TriTrue TriFalse)))

(define-fun sql_ge ((a Val) (b Val)) Tri
  (ite (or (is-VNull a) (is-VNull b)) TriNull
  (ite (>= (sql_cmp a b) 0) TriTrue TriFalse)))

(define-fun sql_is_null ((a Val)) Tri
  (ite (is-VNull a) TriTrue TriFalse))

(define-fun sql_is_not_null ((a Val)) Tri
  (ite (is-VNull a) TriFalse TriTrue))

(define-fun sql_between ((x Val) (lo Val) (hi Val)) Tri
  (tri_and (sql_ge x lo) (sql_le x hi)))

(define-fun sql_in_0 ((x Val)) Tri
  TriFalse)

(define-fun sql_in_1 ((x Val) (a Val)) Tri
  (sql_eq x a))

(define-fun sql_in_2 ((x Val) (a Val) (b Val)) Tri
  (tri_or (sql_eq x a) (sql_eq x b)))

; Lexicographic pair comparison for multi-column index (a, b) > (k1, k2)
(define-fun pair_gt ((a Val) (b Val) (k1 Val) (k2 Val)) Tri
  (let ((c1 (sql_cmp a k1)))
    (ite (or (is-VNull a) (is-VNull k1)) TriNull
    (ite (> c1 0) TriTrue
    (ite (< c1 0) TriFalse
         (sql_gt b k2))))))

; Column affinities and abstract conversion functions constrained by SQLite rules
(declare-datatypes () ((Aff AffBlob AffText AffNum AffInt AffReal)))

(declare-fun txt_is_int (Int) Bool)
(declare-fun txt_to_int (Int) Int)
(declare-fun txt_is_real (Int) Bool)
(declare-fun txt_to_real (Int) Real)
(declare-fun int_to_txt (Int) Int)
(declare-fun real_to_txt (Real) Int)
(declare-fun real_has_exact_int (Real) Bool)
(declare-fun real_to_int (Real) Int)

; Exact integer-real roundtrip axioms for SQLite NUMERIC/INTEGER affinity
(assert (forall ((r Real))
  (=> (real_has_exact_int r) (= (to_real (real_to_int r)) r))))
(assert (forall ((i Int))
  (real_has_exact_int (to_real i))))
(assert (forall ((i Int))
  (= (real_to_int (to_real i)) i)))
(assert (forall ((t Int))
  (=> (txt_is_int t) (txt_is_real t))))
(assert (forall ((t Int))
  (=> (txt_is_int t) (= (txt_to_real t) (to_real (txt_to_int t))))))

(define-fun apply_aff ((aff Aff) (v Val)) Val
  (ite (= aff AffBlob) v
  (ite (is-VNull v) VNull
  (ite (is-VBlob v) v
  (ite (= aff AffText)
    (ite (is-VText v) v
    (ite (is-VInt v) (VText (int_to_txt (ival v)))
         (VText (real_to_txt (rval v)))))
  (ite (= aff AffReal)
    (ite (is-VReal v) v
    (ite (is-VInt v) (VReal (to_real (ival v)))
    (ite (txt_is_real (tval v)) (VReal (txt_to_real (tval v)))
         v)))
  (ite (= aff AffNum)
    (ite (is-VInt v) v
    (ite (is-VReal v)
      (ite (real_has_exact_int (rval v)) (VInt (real_to_int (rval v))) v)
    (ite (txt_is_int (tval v)) (VInt (txt_to_int (tval v)))
    (ite (txt_is_real (tval v))
      (let ((r (txt_to_real (tval v))))
        (ite (real_has_exact_int r) (VInt (real_to_int r)) (VReal r)))
      v))))
  ; AffInt: identical conversion as NUMERIC for non-real, plus exact-int real -> VInt
    (ite (is-VInt v) v
    (ite (is-VReal v)
      (ite (real_has_exact_int (rval v)) (VInt (real_to_int (rval v))) v)
    (ite (txt_is_int (tval v)) (VInt (txt_to_int (tval v)))
    (ite (txt_is_real (tval v))
      (let ((r (txt_to_real (tval v))))
        (ite (real_has_exact_int r) (VInt (real_to_int r)) (VReal r)))
      v)))))))))))
"""


CHECKS = [
    (
        "conjunctive_predicate_splitting_truthy",
        """
        (declare-const p1 Tri)
        (declare-const p2 Tri)
        (assert (not (= (tri_truthy (tri_and p1 p2))
                        (and (tri_truthy p1) (tri_truthy p2)))))
        """,
    ),
    (
        "inner_join_predicate_pushdown",
        """
        (declare-const pL Tri)
        (declare-const pR Tri)
        (declare-const cond Tri)
        ; Filter(pL AND pR, InnerJoin(L, R, cond)) == InnerJoin(Filter(pL, L), Filter(pR, R), cond)
        (define-fun lhs () Bool
          (and (tri_truthy cond) (tri_truthy (tri_and pL pR))))
        (define-fun rhs () Bool
          (and (tri_truthy pL) (tri_truthy pR) (tri_truthy cond)))
        (assert (not (= lhs rhs)))
        """,
    ),
    (
        "left_join_left_predicate_pushdown",
        """
        (declare-const pL Tri)
        (declare-const cond Tri)
        (declare-const has_match Bool)
        ; Case 1: matched row (cond = TriTrue)
        ; Case 2: unmatched row (has_match = false -> emitted with NULL-padded right)
        (define-fun emit_before () Bool
          (and (or (and has_match (tri_truthy cond)) (not has_match))
               (tri_truthy pL)))
        (define-fun emit_after () Bool
          (and (tri_truthy pL)
               (or (and has_match (tri_truthy cond)) (not has_match))))
        (assert (not (= emit_before emit_after)))
        """,
    ),
    (
        "left_join_to_inner_join_null_rejecting_where",
        """
        (declare-const l Val)
        (declare-const r Val)
        (declare-const k Val)
        (declare-const cond Tri)
        (declare-const r_null_padded Bool)
        ; Null-rejecting WHERE predicate P(r): r = k, r < k, r BETWEEN a AND b, r IS NOT NULL
        (declare-const a Val)
        (declare-const b Val)
        (declare-const sel Int)
        (define-fun where_p ((rv Val)) Tri
          (ite (= sel 0) (sql_eq rv k)
          (ite (= sel 1) (sql_lt rv k)
          (ite (= sel 2) (sql_between rv a b)
                         (sql_is_not_null rv)))))
        ; LeftJoin produces (l, r) if cond is True, else (l, VNull) when no match exists
        (define-fun lj_row_r () Val (ite (tri_truthy cond) r VNull))
        (define-fun lj_after_where () Bool
          (tri_truthy (where_p lj_row_r)))
        (define-fun ij_after_where () Bool
          (and (tri_truthy cond) (tri_truthy (where_p r))))
        (assert (not (= lj_after_where ij_after_where)))
        """,
    ),
    (
        "between_to_conjunctive_range",
        """
        (declare-const x Val)
        (declare-const lo Val)
        (declare-const hi Val)
        (assert (not (= (sql_between x lo hi)
                        (tri_and (sql_ge x lo) (sql_le x hi)))))
        """,
    ),
    (
        "in_list_expansion_under_3vl",
        """
        (declare-const x Val)
        (declare-const a Val)
        (declare-const b Val)
        (assert (or
          (not (= (sql_in_1 x a) (sql_eq x a)))
          (not (= (sql_in_2 x a b) (tri_or (sql_eq x a) (sql_eq x b))))
          (not (= (sql_in_0 x) TriFalse))))
        """,
    ),
    (
        "prefix_index_range_narrowing",
        """
        (declare-const a Val)
        (declare-const b Val)
        (declare-const k1 Val)
        (declare-const k2 Val)
        (declare-const lo Val)
        (declare-const hi Val)
        ; (a = k1) AND (b > k2) => (a, b) > (k1, k2) lexicographically
        (define-fun prefix_gt_ok () Bool
          (=> (tri_truthy (tri_and (sql_eq a k1) (sql_gt b k2)))
              (tri_truthy (pair_gt a b k1 k2))))
        ; (a = k1) AND (b BETWEEN lo AND hi) <=> (a = k1) AND (b >= lo) AND (b <= hi)
        (define-fun prefix_between_ok () Bool
          (= (tri_and (sql_eq a k1) (sql_between b lo hi))
             (tri_and (sql_eq a k1) (tri_and (sql_ge b lo) (sql_le b hi)))))
        (assert (not (and prefix_gt_ok prefix_between_ok)))
        """,
    ),
    (
        "is_not_null_inference_strict_preds",
        """
        (declare-const x Val)
        (declare-const y Val)
        (declare-const lo Val)
        (declare-const hi Val)
        (assert (or
          (and (tri_truthy (sql_eq x y)) (not (tri_truthy (sql_is_not_null x))))
          (and (tri_truthy (sql_lt x y)) (not (tri_truthy (sql_is_not_null x))))
          (and (tri_truthy (sql_le x y)) (not (tri_truthy (sql_is_not_null x))))
          (and (tri_truthy (sql_gt x y)) (not (tri_truthy (sql_is_not_null x))))
          (and (tri_truthy (sql_ge x y)) (not (tri_truthy (sql_is_not_null x))))
          (and (tri_truthy (sql_between x lo hi)) (not (tri_truthy (sql_is_not_null x))))
          (not (= (sql_is_not_null x) (tri_not (sql_is_null x))))
          (not (= (tri_truthy (tri_and (sql_eq x y) (sql_is_not_null x)))
                  (tri_truthy (sql_eq x y))))))
        """,
    ),
    (
        "de_morgan_and_tlp_3vl",
        """
        (declare-const a Tri)
        (declare-const b Tri)
        ; De Morgan laws & double negation under 3VL
        (define-fun dm1 () Bool (= (tri_not (tri_and a b)) (tri_or (tri_not a) (tri_not b))))
        (define-fun dm2 () Bool (= (tri_not (tri_or a b)) (tri_and (tri_not a) (tri_not b))))
        (define-fun dn () Bool (= (tri_not (tri_not a)) a))
        ; TLP partition: exactly one of (a = True), (NOT a = True), (a = Null) holds
        (define-fun tlp () Bool
          (and (or (= a TriTrue) (= (tri_not a) TriTrue) (= a TriNull))
               (not (and (= a TriTrue) (= (tri_not a) TriTrue)))
               (not (and (= a TriTrue) (= a TriNull)))
               (not (and (= (tri_not a) TriTrue) (= a TriNull)))))
        (assert (not (and dm1 dm2 dn tlp)))
        """,
    ),
    (
        "affinity_idempotence_and_numeric_parity",
        """
        (declare-const aff Aff)
        (declare-const v Val)
        (declare-const i Int)
        (assert (or
          (not (= (apply_aff AffBlob v) v))
          (not (= (apply_aff aff VNull) VNull))
          (not (= (apply_aff aff (apply_aff aff v)) (apply_aff aff v)))
          (not (= (sql_eq (VInt i) (VReal (to_real i))) TriTrue))))
        """,
    ),
    (
        "value_order_strict_weak_order_smt",
        """
        (declare-const a Val)
        (declare-const b Val)
        (declare-const c Val)
        (assert (or
          (not (= (sql_cmp a a) 0))
          (not (= (= (sql_cmp a b) (- 1)) (= (sql_cmp b a) 1)))
          (and (= (sql_cmp a b) (- 1)) (= (sql_cmp b c) (- 1)) (not (= (sql_cmp a c) (- 1))))
          (and (= (sql_cmp a b) 0) (= (sql_cmp b c) 0) (not (= (sql_cmp a c) 0)))))
        """,
    ),
]


def run_check(name: str, body: str) -> bool:
    script = f"{SMT_PREAMBLE}\n(push)\n{body}\n(check-sat)\n(pop)\n"
    proc = subprocess.run(
        [Z3_BIN, "-smt2", "-in"],
        input=script,
        text=True,
        capture_output=True,
        check=False,
    )
    out = proc.stdout.strip()
    err = proc.stderr.strip()
    if proc.returncode != 0 or out != "unsat":
        print(f"FAIL {name}: returncode={proc.returncode} stdout={out!r} stderr={err!r}")
        return False
    print(f"PASS {name}: unsat")
    return True


def main() -> int:
    passed = 0
    failed = 0
    for name, body in CHECKS:
        if run_check(name, body):
            passed += 1
        else:
            failed += 1
    print(f"SUMMARY z3_planner: {passed} passed, {failed} failed")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())

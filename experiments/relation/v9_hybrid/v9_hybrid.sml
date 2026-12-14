(* Unified facade for V9 Hybrid Relations over --experimental-records (M12B).
   Bundles V9Rel (O(N)/O(log N) relation engine), V9Plan + V9Expr (lazy query
   optimizer + SQLite SQL pushdown), V9Wcoj (CSR/LFTJ cyclic joins),
   V9Ivm (DBSP Z-set incremental maintenance), and V9Oltp (persistent
   HAMT/AVL engines). *)
structure V9Hybrid =
struct
  structure Rel = V9Rel
  structure Plan = V9Plan
  structure Expr = V9Expr
  structure E = V9Expr.E
  structure A = V9Expr.A
  structure Wcoj = V9Wcoj
  structure Ivm = V9Ivm
  structure Oltp = V9Oltp
end

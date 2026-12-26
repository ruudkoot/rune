(* A table of `ROCQ_NAMES` from the intern table that it is in.

   Implements: ROCQ_TABLE where type tables = tables and type item = int and type view = Table.key *)
functor RocqTableFn
  (type tables
   structure Table : INTERN_TABLE
   val table : tables -> Table.table) : ROCQ_TABLE =
struct
  type tables = tables
  type item = int
  type view = Table.key

  fun item (t, v) = Table.intern (table t, v)
  fun view (t, x) = Table.get (table t, x)
  fun number x = x
  fun size t = Table.size (table t)
  fun nth (t, i) = if 0 <= i andalso i < size t then i else raise Subscript
end

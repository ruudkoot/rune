(* Sealed static-row table functor backed by `Rel.t`'s unboxed columnar
   execution engine and Darwen functional dependencies.

   Implements: REL_TABLE where type row = S.row and type key = S.key *)
functor RelTableFn (S : REL_SCHEMA) :> REL_TABLE
  where type row = S.row
  where type key = S.key =
struct
  type row = S.row
  type key = S.key
  type t = Rel.t

  val keyAny : RelCol.any_col = RelCol.any S.keyCol

  val emptyBase : Rel.t =
    RelRecord.fromRecordsWithKey [keyAny] S.fields []

  val keyFds : FdSet.t = Rel.fds emptyBase

  val combinedFds : FdSet.t =
    if FdSet.isEmpty S.fds then keyFds
    else FdSet.fromList (FdSet.toList keyFds @ FdSet.toList S.fds)

  val empty : t =
    if FdSet.isEmpty S.fds then emptyBase
    else Rel.withFds combinedFds emptyBase

  val expectedCols : RelCol.col_data list = RelInternal.columnsOf empty
  val expectedColNames : string list = List.map RelCol.dataName expectedCols

  fun attachSchemaFdsAndKey (r : Rel.t) : Rel.t =
    let
      val rStrict = Rel.withRejectNaN true r
      val rKeyed = Rel.addKey [keyAny] rStrict
    in
      if FdSet.isEmpty S.fds then rKeyed
      else
        let
          val mergedFds = FdSet.fromList (FdSet.toList (Rel.fds rKeyed) @ FdSet.toList S.fds)
        in
          Rel.withFds mergedFds rKeyed
        end
    end

  fun fromList (rows : row list) : t =
    case rows of
      [] => empty
    | _ =>
        let
          val r0 = RelRecord.fromRecordsWithKey [keyAny] S.fields rows
          val r1 =
            if FdSet.isEmpty S.fds then r0
            else Rel.withFds combinedFds r0
        in
          Rel.buildHashIndex [keyAny] r1
        end

  fun toList (tbl : t) : row list =
    RelRecord.toRecords S.decode tbl

  fun size (tbl : t) : int =
    Rel.nrows tbl

  fun lookup (k : key, tbl : t) : row option =
    Option.map S.decode (Rel.lookupRow (S.keyCol, k) tbl)

  fun select (pred : bool RelExpr.t) (tbl : t) : t =
    Rel.select pred tbl

  fun selectRow (pred : row -> bool) (tbl : t) : t =
    let
      val r = Rel.materialize tbl
      val n = Rel.nrows r
    in
      if n = 0 then r
      else
        let
          val kept = DynArray.new (Int.min (n, 64), 0)
          fun loop i =
            if i >= n then ()
            else
              (if pred (S.decode (Rel.rowAt (r, i))) then
                 DynArray.push (kept, i)
               else ();
               loop (i + 1))
          val () = loop 0
          val idxs = DynArray.toVector kept
        in
          if Vector.length idxs = n then r
          else
            let
              val gathered = List.map (fn c => RelColInternal.gather (c, idxs)) (RelInternal.columnsOf r)
            in
              RelInternal.fromMaterialized {
                cols = gathered,
                fds = RelInternal.fdsOf r,
                rejectNaN = RelInternal.rejectNaNOf r,
                telemetry = RelInternal.telemetryOf r
              }
            end
        end
    end

  fun union (a : t, b : t) : t =
    attachSchemaFdsAndKey (Rel.union (a, b))

  fun difference (a : t, b : t) : t =
    Rel.difference (a, b)

  fun toRel (tbl : t) : Rel.t = tbl

  fun fromRel (r : Rel.t) : t =
    let
      val sch = Rel.schema r
      val expectedCount = List.length expectedCols
      val actualCount = List.length sch
      val () =
        if actualCount <> expectedCount then
          raise Rel.SchemaError ("RelTableFn.fromRel: expected " ^ Int.toString expectedCount
                                 ^ " columns, got " ^ Int.toString actualCount)
        else ()
      val () =
        List.app (fn ec =>
          let
            val nm = RelCol.dataName ec
            val k = RelCol.dataKind ec
          in
            case List.find (fn (n, _) => n = nm) sch of
              NONE => raise Rel.ColumnNotFound ("RelTableFn.fromRel: missing column '" ^ nm ^ "'")
            | SOME (_, actualKind) =>
                if actualKind = k then ()
                else raise RelCol.TypeMismatch ("RelTableFn.fromRel: kind mismatch on column '" ^ nm ^ "'")
          end) expectedCols
      val rMat = Rel.materialize r
      val orderedCols =
        List.map (fn ec =>
          let
            val nm = RelCol.dataName ec
            val rc = RelInternal.colAt (rMat, nm)
          in
            if RelColInternal.dataMatches (ec, rc) then rc
            else raise RelCol.TypeMismatch ("RelTableFn.fromRel: column type witness mismatch on '" ^ nm ^ "'")
          end) expectedCols
      val reordered =
        RelInternal.fromMaterialized {
          cols = orderedCols,
          fds = RelInternal.fdsOf rMat,
          rejectNaN = true,
          telemetry = RelInternal.telemetryOf rMat
        }
    in
      attachSchemaFdsAndKey reordered
    end
end

(* Typed Standard ML record ingestion and export bridges (`RelRecord`)
   connecting static SML records to unboxed columnar `Rel.t` storage.

   Implements: REL_RECORD *)
structure RelRecord :> REL_RECORD =
struct
  datatype 'r field = Field of {
    col : RelCol.any_col,
    buildFromVec : 'r vector -> RelCol.col_data
  }

  fun field (c : 'a RelCol.col) (get : 'r -> 'a) : 'r field =
    Field {
      col = RelCol.any c,
      buildFromVec = fn (rows : 'r vector) =>
        RelCol.tabulate c (Vector.length rows) (fn i => get (Vector.sub (rows, i)))
    }

  fun fieldOpt (c : 'a RelCol.col) (get : 'r -> 'a option) : 'r field =
    Field {
      col = RelCol.any c,
      buildFromVec = fn (rows : 'r vector) =>
        RelCol.tabulateOpt c (Vector.length rows) (fn i => get (Vector.sub (rows, i)))
    }

  fun checkUniqueFieldNames (fields : 'r field list) : unit =
    let
      val seen = StringTable.create (List.length fields * 2 + 4)
    in
      List.app (fn Field {col, ...} =>
        let val nm = RelCol.anyName col
        in
          if StringTable.member (seen, nm) then
            raise Rel.SchemaError ("RelRecord: duplicate field name '" ^ nm ^ "'")
          else StringTable.insert (seen, nm, ())
        end) fields
    end

  fun buildColumns (fields : 'r field list, rows : 'r list) : RelCol.col_data list =
    let
      val () = checkUniqueFieldNames fields
      val rowVec = Vector.fromList rows
    in
      List.map (fn Field {buildFromVec, ...} => buildFromVec rowVec) fields
    end

  fun fromRecords (fields : 'r field list) (rows : 'r list) : Rel.t =
    Rel.fromColumns (buildColumns (fields, rows))

  fun fromRecordsWithKey (keys : RelCol.any_col list) (fields : 'r field list) (rows : 'r list) : Rel.t =
    Rel.fromColumnsWithKey keys (buildColumns (fields, rows))

  fun toRecords (decode : Rel.row -> 'r) (r : Rel.t) : 'r list =
    let
      val r' = Rel.materialize r
      val n = Rel.nrows r'
      fun loop (i, acc) =
        if i >= n then List.rev acc
        else loop (i + 1, decode (Rel.rowAt (r', i)) :: acc)
    in
      loop (0, [])
    end

  fun toRecordsOrdered (decode : Rel.row -> 'r) (ord : Rel.ordered) : 'r list =
    let
      val n = Rel.orderedNrows ord
      fun loop (i, acc) =
        if i >= n then List.rev acc
        else loop (i + 1, decode (RelInternal.orderedRowAt (ord, i)) :: acc)
    in
      loop (0, [])
    end
end

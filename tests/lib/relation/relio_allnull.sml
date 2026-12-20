(* libraries: test/unit collections calendar math/float math/stats rational csv relation *)
(* Regression tests for RelIo ingestion of all-null columns (AllNull sentinel)
   across CSV inference, typed CSV parsing, JSON, and NDJSON. *)
structure RelationRelIoAllNullTest =
struct
  val check = Expect.that

  fun vecToList v = Vector.foldr (op ::) [] v

  fun testAllNullCsvInfer () =
    let
      val csvText = "id,empty_col,na_col\n1,,NA\n2,null,\n3,N/A,NaN\n"
      val r = RelIo.fromCsvInfer {options = Csv.defaultOptions, sampleRows = 10} csvText
      val cEmpty = RelCol.string "empty_col"
      val cNa = RelCol.string "na_col"
      val dEmpty = Rel.colData (r, "empty_col")
    in
      check ("fromCsvInfer AllNull nrows=3", Rel.nrows r = 3);
      check ("fromCsvInfer AllNull kind=KString",
             Rel.colKind (r, "empty_col") = RelCol.KString
             andalso Rel.colKind (r, "na_col") = RelCol.KString);
      check ("fromCsvInfer AllNull nullCount=3",
             RelCol.hasNulls dEmpty andalso RelCol.nullCount dEmpty = 3);
      check ("fromCsvInfer AllNull getColOpt all NONE",
             vecToList (Rel.getColOpt cEmpty r) = [NONE, NONE, NONE]
             andalso vecToList (Rel.getColOpt cNa r) = [NONE, NONE, NONE])
    end

  fun testAllNullTypedCsv () =
    let
      val cId = RelCol.int "id"
      val csvText = "id,x\n1,\n2,NA\n"
      fun checkTyped (lbl, cAny) =
        let
          val r = RelIo.fromCsvString {schema = [RelCol.any cId, cAny], options = Csv.defaultOptions} csvText
          val d = Rel.colData (r, "x")
        in
          check ("fromCsvString all-null " ^ lbl ^ " nrows=2", Rel.nrows r = 2);
          check ("fromCsvString all-null " ^ lbl ^ " nullCount=2", RelCol.nullCount d = 2)
        end
    in
      List.app checkTyped
        [("int", RelCol.any (RelCol.int "x")),
         ("int64", RelCol.any (RelCol.int64 "x")),
         ("real", RelCol.any (RelCol.real "x")),
         ("bool", RelCol.any (RelCol.bool "x")),
         ("date", RelCol.any (RelCol.date "x")),
         ("instant", RelCol.any (RelCol.instant "x")),
         ("rational", RelCol.any (RelCol.rational "x")),
         ("string", RelCol.any (RelCol.string "x"))]
    end

  fun testAllNullJsonNdjson () =
    let
      val cId = RelCol.int "id"
      val cG = RelCol.string "g"
      val cN = RelCol.int "n"
      val schema = [RelCol.any cId, RelCol.any cG, RelCol.any cN]
      val jText = "[{\"id\":1,\"g\":null,\"n\":null},{\"id\":2,\"g\":null,\"n\":null}]"
      val ndText = "{\"id\":1,\"g\":null,\"n\":null}\n{\"id\":2,\"g\":null,\"n\":null}\n"
      val rJ = RelIo.fromJsonString schema jText
      val rN = RelIo.fromNdjson schema ndText
    in
      check ("fromJsonString all-null nrows=2", Rel.nrows rJ = 2);
      check ("fromJsonString all-null getColOpt",
             vecToList (Rel.getColOpt cG rJ) = [NONE, NONE]
             andalso vecToList (Rel.getColOpt cN rJ) = [NONE, NONE]);
      check ("fromNdjson all-null nrows=2", Rel.nrows rN = 2);
      check ("fromNdjson all-null getColOpt",
             vecToList (Rel.getColOpt cG rN) = [NONE, NONE]
             andalso vecToList (Rel.getColOpt cN rN) = [NONE, NONE])
    end

  val tests =
    Test.describe "relation/relio_allnull"
      [Test.it "RelIo-fromCsvInfer-AllNull" testAllNullCsvInfer,
       Test.it "RelIo-fromCsvString-AllNull-typed" testAllNullTypedCsv,
       Test.it "RelIo-JSON-NDJSON-AllNull" testAllNullJsonNdjson]
end

structure RelationRelIoAllNullMain =
  Main (struct val name = "relation/relio_allnull" val tests = RelationRelIoAllNullTest.tests end)
val () = RelationRelIoAllNullMain.main ()

(* M14 capped-heap bomb-resistance and O(header) streaming proof for lib/nn,
   lib/nn/onnx, and lib/nn/llm inside a hard 16 MiB VM heap cap
   (--heap-size 16777216 --heap-limit 16777216):
     1. onnx-proto-depth-70: nested GraphProto inside AttributeProto > maxProtoDepth=64
     2. onnx-tensor-dims-and-raw-mismatch: 1e9x1e9 dims & raw_data mismatch pre-alloc rejection
     3. onnx-max-nodes-and-cycle: maxNodes limit & cyclic graph rejection
     4. onnx-external-traversal: LOC_EXTERNAL path traversal (../, abs, NUL, sibling)
     5. onnx-wire-varint-and-group: >10-byte varint & wire group type 3/4 rejection
     6. gguf-1e9-counts-and-2gib-string: 10^9 counts & 2 GiB string pre-alloc rejection
     7. gguf-nested-array-depth-70: nested KvTypeArray > maxMetadataDepth=64
     8. gguf-alignment-rank-oob-and-block: bad alignment, rank>maxRank, OOB offset, bad Q4_K dim
     9. tokenizer-bombs: maxTokens, maxMerges, and deep tokenizer.json nesting
    10. checkpoint-and-paramtree-bombs: 1 GiB safetensors header, overlapping offsets, manifest traversal
    11. streaming-inspect-64mib: Gguf.inspectSource & Onnx.inspectSource over 64 MiB virtual sources *)
structure NnBombBound =
struct
  structure E = NnError
  structure L = NnLimits
  structure O = Onnx
  structure OO = OnnxOpt
  structure G = Gguf
  structure GQ = GgufQuant
  structure Tok = NnTokenizer
  structure Ckpt = NnCheckpoint
  structure PT = ParamTree
  structure T = Tensor
  structure D = TensorDtype

  val lim = L.defaultLimits

  fun raisesNn (name : string, codes : E.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn E.NnError {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun varint (u : IntInf.int) : Word8Vector.vector =
    let
      val bb = ByteBuf.new 10
      val () = Leb128.pushUnsigned (bb, u)
    in
      ByteBuf.toVector bb
    end

  fun pbFieldBytes (fieldNum : int, payload : Word8Vector.vector) : Word8Vector.vector =
    Word8Vector.concat [
      varint (IntInf.fromInt (fieldNum * 8 + 2)),
      varint (IntInf.fromInt (Word8Vector.length payload)),
      payload
    ]

  fun pbFieldVarint (fieldNum : int, v : IntInf.int) : Word8Vector.vector =
    Word8Vector.concat [varint (IntInf.fromInt (fieldNum * 8)), varint v]

  fun pbFieldString (fieldNum : int, s : string) : Word8Vector.vector =
    pbFieldBytes (fieldNum, Byte.stringToBytes s)

  fun le32Bytes (w : Word32.word) : Word8Vector.vector =
    let
      fun b sh = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
    in
      Word8Vector.fromList [b 0w0, b 0w8, b 0w16, b 0w24]
    end

  fun le64Bytes (w : IntInf.int) : Word8Vector.vector =
    let
      val two8 = IntInf.fromInt 256
      fun byteAt (0, x) = Word8.fromInt (IntInf.toInt (IntInf.mod (x, two8)))
        | byteAt (k, x) = byteAt (k - 1, IntInf.div (x, two8))
    in
      Word8Vector.tabulate (8, fn i => byteAt (i, w))
    end

  (* 1. ONNX nested GraphProto inside AttributeProto depth 70 *)
  fun bomb1OnnxProtoDepth () : bool =
    let
      fun mkDeepGraph (0) : O.graph = O.emptyGraph
        | mkDeepGraph (d) =
            let
              val inner = mkDeepGraph (d - 1)
              val nd : O.node = {
                input = [], output = ["y" ^ Int.toString d], name = "n" ^ Int.toString d,
                opType = "If", domain = "",
                attribute = [{name = "then_branch", value = O.AttrGraph inner, docString = ""}],
                docString = ""
              }
            in
              {name = "g" ^ Int.toString d, node = [nd], initializer = [],
               input = [], output = [], valueInfo = [], docString = ""}
            end
      val deepModel : O.model = {
        irVersion = IntInf.fromInt 9,
        opsetImport = [{domain = "", version = IntInf.fromInt 17}],
        producerName = "", producerVersion = "", domain = "",
        modelVersion = IntInf.fromInt 1, docString = "",
        graph = SOME (mkDeepGraph 70),
        metadataProps = []
      }
      val bytes = O.encode deepModel
    in
      raisesNn ("onnx-proto-depth-70-decode", [E.LimitExceeded, E.FormatError],
        fn () => O.decode lim bytes)
      andalso raisesNn ("onnx-proto-depth-70-validate", [E.LimitExceeded, E.FormatError],
        fn () => O.validate lim deepModel)
    end

  (* 2. ONNX TensorProto huge dims & raw_data mismatch *)
  fun bomb2OnnxTensorDimsAndRaw () : bool =
    let
      val hugeTp : O.tensor_proto = {
        dims = [IntInf.fromInt 1000000000, IntInf.fromInt 1000000000],
        dataType = O.DT_FLOAT,
        name = "huge",
        rawData = SOME (Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]),
        floatData = [], doubleData = [], int32Data = [],
        int64Data = [], uint64Data = [], stringData = [],
        dataLocation = O.LOC_DEFAULT, externalData = [], docString = ""
      }
      val hugeModel : O.model = {
        irVersion = IntInf.fromInt 9,
        opsetImport = [{domain = "", version = IntInf.fromInt 17}],
        producerName = "", producerVersion = "", domain = "",
        modelVersion = IntInf.fromInt 1, docString = "",
        graph = SOME {name = "g", node = [], initializer = [hugeTp],
                      input = [], output = [], valueInfo = [], docString = ""},
        metadataProps = []
      }
      val rawMismatchTp : O.tensor_proto = {
        dims = [IntInf.fromInt 4, IntInf.fromInt 4],
        dataType = O.DT_FLOAT,
        name = "bad_raw",
        rawData = SOME (Word8Vector.fromList [0w1, 0w2]),
        floatData = [], doubleData = [], int32Data = [],
        int64Data = [], uint64Data = [], stringData = [],
        dataLocation = O.LOC_DEFAULT, externalData = [], docString = ""
      }
      val hugeBytes = O.encode hugeModel
    in
      raisesNn ("onnx-huge-dims-toDynTensor", [E.LimitExceeded, E.FormatError],
        fn () => O.toDynTensor hugeTp)
      andalso raisesNn ("onnx-huge-dims-decode", [E.LimitExceeded, E.FormatError],
        fn () => O.decode lim hugeBytes)
      andalso raisesNn ("onnx-raw-data-mismatch", [E.FormatError],
        fn () => O.toDynTensor rawMismatchTp)
    end

  (* 3. ONNX maxNodes limit & cyclic graph *)
  fun bomb3OnnxMaxNodesAndCycle () : bool =
    let
      val nodes10 = List.tabulate (10, fn i => {
        input = [if i = 0 then "x" else "t" ^ Int.toString (i - 1)],
        output = ["t" ^ Int.toString i],
        name = "n" ^ Int.toString i,
        opType = "Relu", domain = "", attribute = [], docString = ""
      })
      val m10 : O.model = {
        irVersion = IntInf.fromInt 9,
        opsetImport = [{domain = "", version = IntInf.fromInt 17}],
        producerName = "", producerVersion = "", domain = "",
        modelVersion = IntInf.fromInt 1, docString = "",
        graph = SOME {name = "g", node = nodes10, initializer = [],
                      input = [], output = [], valueInfo = [], docString = ""},
        metadataProps = []
      }
      val bytes10 = O.encode m10
      val tightNodesLim : L.limits = {
        maxProtoDepth = 64, maxMetadataDepth = 64, maxNodes = 4,
        maxTensorBytes = #maxTensorBytes lim, maxHeaderBytes = #maxHeaderBytes lim,
        maxStringBytes = #maxStringBytes lim, maxElements = #maxElements lim,
        maxEntries = #maxEntries lim, maxRank = #maxRank lim, maxArrayLen = #maxArrayLen lim,
        maxTokens = #maxTokens lim, maxMerges = #maxMerges lim, maxKvSeqLen = #maxKvSeqLen lim
      }
      val cycGraph : O.graph = {
        name = "cyc",
        node = [
          {input = ["b"], output = ["a"], name = "n0", opType = "Relu", domain = "", attribute = [], docString = ""},
          {input = ["a"], output = ["b"], name = "n1", opType = "Relu", domain = "", attribute = [], docString = ""}
        ],
        initializer = [], input = [], output = [], valueInfo = [], docString = ""
      }
    in
      raisesNn ("onnx-maxNodes-exceeded", [E.LimitExceeded],
        fn () => O.decode tightNodesLim bytes10)
      andalso raisesNn ("onnx-cyclic-graph-toposort", [E.FormatError],
        fn () => OO.toposort cycGraph)
    end

  (* 4. ONNX LOC_EXTERNAL path traversal *)
  fun bomb4OnnxExternalTraversal () : bool =
    let
      fun mkExtTp loc = {
        dims = [IntInf.fromInt 4],
        dataType = O.DT_FLOAT,
        name = "ext",
        rawData = NONE,
        floatData = [], doubleData = [], int32Data = [],
        int64Data = [], uint64Data = [], stringData = [],
        dataLocation = O.LOC_EXTERNAL,
        externalData = [("location", loc), ("offset", "0"), ("length", "16")],
        docString = ""
      }
      val baseDir = "/tmp/nn_bomb_ext_dir"
    in
      raisesNn ("onnx-ext-dotdot", [E.FormatError],
        fn () => O.resolveExternalData {baseDir = baseDir, limits = lim} (mkExtTp "../../etc/passwd"))
      andalso raisesNn ("onnx-ext-abs", [E.FormatError],
        fn () => O.resolveExternalData {baseDir = baseDir, limits = lim} (mkExtTp "/etc/passwd"))
      andalso raisesNn ("onnx-ext-nul", [E.FormatError],
        fn () => O.resolveExternalData {baseDir = baseDir, limits = lim} (mkExtTp "weights\000.bin"))
      andalso raisesNn ("onnx-ext-sibling", [E.FormatError],
        fn () => O.resolveExternalData {baseDir = baseDir, limits = lim} (mkExtTp "../nn_bomb_ext_dir_evil/w.bin"))
    end

  (* 5. ONNX overlong varint (>10 bytes) & deprecated wire group 3/4 *)
  fun bomb5OnnxWireBombs () : bool =
    let
      val overlongVarint = Word8Vector.fromList (
        [0wx08] @ List.tabulate (11, fn _ => 0wx80) @ [0wx01])
      val groupWire3 = Word8Vector.fromList [0wx0B, 0wx0C]
    in
      raisesNn ("onnx-overlong-varint", [E.FormatError],
        fn () => O.decode lim overlongVarint)
      andalso raisesNn ("onnx-wire-group-3", [E.FormatError],
        fn () => O.decode lim groupWire3)
    end

  (* 6. GGUF 10^9 counts & 2 GiB string length bombs *)
  fun bomb6GgufHugeCountsAndStrings () : bool =
    let
      val ggufMagic = Byte.stringToBytes "GGUF"
      val ver3 = le32Bytes 0w3
      val hdr1e9 = Word8Vector.concat [
        ggufMagic, ver3,
        le64Bytes (IntInf.fromInt 1000000000),
        le64Bytes (IntInf.fromInt 1000000000)
      ]
      val hdr2GiBStr = Word8Vector.concat [
        ggufMagic, ver3,
        le64Bytes (IntInf.fromInt 0),
        le64Bytes (IntInf.fromInt 1),
        le64Bytes (IntInf.fromInt 2147483647),
        Byte.stringToBytes "abcd"
      ]
    in
      raisesNn ("gguf-1e9-counts", [E.LimitExceeded],
        fn () => G.inspectSource lim (ByteSource.fromBytes hdr1e9))
      andalso raisesNn ("gguf-2gib-string", [E.LimitExceeded],
        fn () => G.inspectSource lim (ByteSource.fromBytes hdr2GiBStr))
    end

  (* 7. GGUF nested ARRAY depth 70 > maxMetadataDepth=64 *)
  fun bomb7GgufNestedArrayDepth () : bool =
    let
      val ggufMagic = Byte.stringToBytes "GGUF"
      val ver3 = le32Bytes 0w3
      val keyStr = Word8Vector.concat [le64Bytes (IntInf.fromInt 1), Byte.stringToBytes "k"]
      val arrHdr = Word8Vector.concat [le32Bytes 0w9, le64Bytes (IntInf.fromInt 1)]
      val leafHdr = Word8Vector.concat [le32Bytes 0w4, le64Bytes (IntInf.fromInt 1), le32Bytes 0w42]
      fun wrap (0, acc) = acc
        | wrap (d, acc) = wrap (d - 1, Word8Vector.concat [arrHdr, acc])
      val payload = Word8Vector.concat [
        ggufMagic, ver3,
        le64Bytes (IntInf.fromInt 0),
        le64Bytes (IntInf.fromInt 1),
        keyStr,
        le32Bytes 0w9,
        wrap (70, leafHdr)
      ]
    in
      raisesNn ("gguf-nested-array-depth-70", [E.LimitExceeded],
        fn () => G.inspectSource lim (ByteSource.fromBytes payload))
    end

  (* 8. GGUF alignment, rank > maxRank, OOB offset, & non-block-aligned Q4_K dim *)
  fun bomb8GgufFormatAndQuantBombs () : bool =
    let
      val ggufMagic = Byte.stringToBytes "GGUF"
      val ver3 = le32Bytes 0w3
      val badAlign = Word8Vector.concat [
        ggufMagic, ver3,
        le64Bytes (IntInf.fromInt 0),
        le64Bytes (IntInf.fromInt 1),
        le64Bytes (IntInf.fromInt 17), Byte.stringToBytes "general.alignment",
        le32Bytes 0w4,
        le32Bytes 0w3
      ]
      (* Tensor claiming n_dims = 40 (> maxRank = 32) *)
      val badRank = Word8Vector.concat [
        ggufMagic, ver3,
        le64Bytes (IntInf.fromInt 1),
        le64Bytes (IntInf.fromInt 0),
        le64Bytes (IntInf.fromInt 1), Byte.stringToBytes "t",
        le32Bytes 0w40,
        Word8Vector.concat (List.tabulate (40, fn _ => le64Bytes (IntInf.fromInt 1))),
        le32Bytes 0w0,
        le64Bytes (IntInf.fromInt 0)
      ]
      (* Truncated payload causing OOB tensor offset in readTensorBytes *)
      val fullSmall = G.encode {
        metadata = [],
        tensors = [("w", GQ.quantize GQ.F32 (T.zeros D.f32 [8]))]
      }
      val fullHdr = G.inspectSource lim (ByteSource.fromBytes fullSmall)
      val truncSrc = ByteSource.fromBytes (Word8VectorSlice.vector (Word8VectorSlice.slice (fullSmall, 0, SOME (Word8Vector.length fullSmall - 8))))
    in
      raisesNn ("gguf-non-pow2-alignment", [E.FormatError, E.InvalidArgument],
        fn () => G.inspectSource lim (ByteSource.fromBytes badAlign))
      andalso raisesNn ("gguf-rank-40", [E.LimitExceeded],
        fn () => G.inspectSource lim (ByteSource.fromBytes badRank))
      andalso raisesNn ("gguf-oob-tensor-read", [E.FormatError, E.IoError],
        fn () => G.readTensorBytes lim truncSrc fullHdr "w")
      andalso raisesNn ("gguf-q4k-non-multiple-256", [E.ShapeMismatch],
        fn () => GQ.tensorBytes GQ.Q4_K [33])
    end

  (* 9. Tokenizer bombs: maxTokens, maxMerges, deep tokenizer.json *)
  fun bomb9TokenizerBombs () : bool =
    let
      val tokHdrBytes = G.encode {
        metadata = [
          ("tokenizer.ggml.model", G.KvString "gpt2"),
          ("tokenizer.ggml.tokens", G.KvArray {elemType = G.KvTypeString, items = [G.KvString "a", G.KvString "b", G.KvString "ab"]}),
          ("tokenizer.ggml.merges", G.KvArray {elemType = G.KvTypeString, items = [G.KvString "a b"]})
        ],
        tensors = []
      }
      val tokHdr = G.inspectSource lim (ByteSource.fromBytes tokHdrBytes)
      val limTok : L.limits = {
        maxProtoDepth = 64, maxMetadataDepth = 64, maxNodes = 100,
        maxTensorBytes = #maxTensorBytes lim, maxHeaderBytes = #maxHeaderBytes lim,
        maxStringBytes = #maxStringBytes lim, maxElements = #maxElements lim,
        maxEntries = #maxEntries lim, maxRank = #maxRank lim, maxArrayLen = #maxArrayLen lim,
        maxTokens = 2, maxMerges = 10, maxKvSeqLen = 10
      }
      val limMrg : L.limits = {
        maxProtoDepth = 64, maxMetadataDepth = 64, maxNodes = 100,
        maxTensorBytes = #maxTensorBytes lim, maxHeaderBytes = #maxHeaderBytes lim,
        maxStringBytes = #maxStringBytes lim, maxElements = #maxElements lim,
        maxEntries = #maxEntries lim, maxRank = #maxRank lim, maxArrayLen = #maxArrayLen lim,
        maxTokens = 10, maxMerges = 0, maxKvSeqLen = 10
      }
      val deepJson = BombHarness.repeatStr ("{\"a\":", 600) ^ "1" ^ BombHarness.repeatStr ("}", 600)
      val deepJsonBomb = BombHarness.expectReject {
        name = "tokenizer-deep-json-600",
        run = fn () => Tok.fromHfJson lim deepJson,
        isExpected = fn E.NnError {code, ...} => code = E.LimitExceeded orelse code = E.FormatError
                      | JsonPos.JsonError _ => true
                      | _ => false
      }
    in
      raisesNn ("tokenizer-maxTokens", [E.LimitExceeded], fn () => Tok.fromGguf limTok tokHdr)
      andalso raisesNn ("tokenizer-maxMerges", [E.LimitExceeded], fn () => Tok.fromGguf limMrg tokHdr)
      andalso deepJsonBomb
    end

  (* 10. Checkpoint .safetensors & ParamTree manifest traversal bombs *)
  fun bomb10CheckpointAndParamTreeBombs () : bool =
    let
      val prefix = "/tmp/nn_bomb_ckpt"
      val stPath = prefix ^ ".safetensors"
      val jsPath = prefix ^ ".json"
      fun writeBytes (p, v) =
        let val os = BinIO.openOut p
        in BinIO.output (os, v); BinIO.closeOut os end
      fun writeStr (p, s) =
        let val os = TextIO.openOut p
        in TextIO.output (os, s); TextIO.closeOut os end
      fun cleanup () =
        (OS.FileSys.remove stPath handle _ => ();
         OS.FileSys.remove jsPath handle _ => ())
      val () = writeStr (jsPath, "{\"epoch\":1,\"step\":1,\"metadata\":{}}")

      (* 1 GiB safetensors header *)
      val hugeHdrSt = Word8Vector.concat [le64Bytes (IntInf.fromInt 1073741824), Byte.stringToBytes "{}"]
      val () = writeBytes (stPath, hugeHdrSt)
      val okHuge = raisesNn ("ckpt-safetensors-1gib-header", [E.LimitExceeded],
        fn () => Ckpt.load lim D.f32 prefix)

      (* Overlapping offsets in safetensors *)
      val ovJson = "{\"a\":{\"dtype\":\"F32\",\"shape\":[2],\"data_offsets\":[0,8]},\"b\":{\"dtype\":\"F32\",\"shape\":[2],\"data_offsets\":[4,12]}}"
      val ovHdr = Word8Vector.concat [
        le64Bytes (IntInf.fromInt (String.size ovJson)),
        Byte.stringToBytes ovJson,
        Word8Vector.tabulate (12, fn _ => 0w0)
      ]
      val () = writeBytes (stPath, ovHdr)
      val okOv = raisesNn ("ckpt-safetensors-overlapping-offsets", [E.FormatError],
        fn () => Ckpt.load lim D.f32 prefix)
      val () = cleanup ()

      (* ParamTree manifest.tsv traversal *)
      val ptDir = "/tmp/nn_bomb_pt_dir"
      fun rmRf d = ignore (OS.Process.system ("rm -rf '" ^ d ^ "'"))
      val () = rmRf ptDir
      val () = OS.FileSys.mkDir ptDir
      val () = writeStr (ptDir ^ "/manifest.tsv", "bad\t../escape.npy\tf64\n")
      val okPt = raisesNn ("paramtree-manifest-traversal", [E.FormatError, E.InvalidArgument],
        fn () => PT.loadNpyDir D.f64 ptDir)
      val () = rmRf ptDir
    in
      okHuge andalso okOv andalso okPt
    end

  (* 11. 64 MiB virtual streaming inspectSource for GGUF and ONNX inside 16 MiB heap *)
  fun bomb11Streaming64MiB () : bool =
    let
      val payloadBytes = IntInf.fromInt (64 * 1024 * 1024)

      (* GGUF: header for [16384, 1024] F32 tensor = 67,108,864 bytes *)
      val ggufHdrOnly = Word8Vector.concat [
        Byte.stringToBytes "GGUF",
        le32Bytes 0w3,
        le64Bytes (IntInf.fromInt 1),
        le64Bytes (IntInf.fromInt 1),
        le64Bytes (IntInf.fromInt 12), Byte.stringToBytes "general.name",
        le32Bytes 0w8,
        le64Bytes (IntInf.fromInt 6), Byte.stringToBytes "stream",
        le64Bytes (IntInf.fromInt 3), Byte.stringToBytes "big",
        le32Bytes 0w2,
        le64Bytes (IntInf.fromInt 1024),
        le64Bytes (IntInf.fromInt 16384),
        le32Bytes 0w0,
        le64Bytes (IntInf.fromInt 0)
      ]
      val ggufHdrLen = Word8Vector.length ggufHdrOnly
      val ggufTotal = IntInf.+ (IntInf.fromInt (ggufHdrLen + 64), payloadBytes)
      val ggufSrc = ByteSource.fromReader {
        size = ggufTotal,
        readAt = (fn (off, len) =>
          if IntInf.> (IntInf.+ (off, IntInf.fromInt len), IntInf.fromInt 65536) then
            raise Fail "Gguf.inspectSource read into 64 MiB payload!"
          else
            let
              val start = IntInf.toInt off
            in
              Word8Vector.tabulate (len, fn i =>
                let val p = start + i
                in if p < ggufHdrLen then Word8Vector.sub (ggufHdrOnly, p) else 0w0 end)
            end),
        close = fn () => ()
      }
      val gh = G.inspectSource lim ggufSrc
      val () = ByteSource.close ggufSrc

      (* ONNX: ModelProto -> GraphProto -> TensorProto(dims=[16384,1024], DT_FLOAT, name="big", raw_data=64MiB) *)
      val tpPrefix = Word8Vector.concat [
        pbFieldVarint (1, IntInf.fromInt 16384),
        pbFieldVarint (1, IntInf.fromInt 1024),
        pbFieldVarint (2, IntInf.fromInt 1),
        pbFieldString (8, "big"),
        varint (IntInf.fromInt (9 * 8 + 2)),
        varint payloadBytes
      ]
      val tpLen = IntInf.+ (IntInf.fromInt (Word8Vector.length tpPrefix), payloadBytes)
      val gpPrefix = Word8Vector.concat [
        pbFieldString (2, "stream_g"),
        varint (IntInf.fromInt (5 * 8 + 2)),
        varint tpLen,
        tpPrefix
      ]
      val gpLen = IntInf.+ (IntInf.fromInt (Word8Vector.length gpPrefix), payloadBytes)
      val mpPrefix = Word8Vector.concat [
        pbFieldVarint (1, IntInf.fromInt 9),
        varint (IntInf.fromInt (7 * 8 + 2)),
        varint gpLen,
        gpPrefix
      ]
      val mpPrefixLen = Word8Vector.length mpPrefix
      val onnxTotal = IntInf.+ (IntInf.fromInt mpPrefixLen, payloadBytes)
      val onnxSrc = ByteSource.fromReader {
        size = onnxTotal,
        readAt = (fn (off, len) =>
          if IntInf.> (IntInf.+ (off, IntInf.fromInt len), IntInf.fromInt 65536) then
            raise Fail "Onnx.inspectSource read into 64 MiB raw_data payload!"
          else
            let
              val start = IntInf.toInt off
            in
              Word8Vector.tabulate (len, fn i =>
                let val p = start + i
                in if p < mpPrefixLen then Word8Vector.sub (mpPrefix, p) else 0w0 end)
            end),
        close = fn () => ()
      }
      val om = O.inspectSource lim onnxSrc
      val () = ByteSource.close onnxSrc
    in
      #version gh = 3
      andalso G.getString gh "general.name" = SOME "stream"
      andalso (case G.findTensor gh "big" of SOME ti => #dims ti = [16384, 1024] | NONE => false)
      andalso #graphName om = "stream_g"
      andalso (case #initializers om of
                 [ts] => #name ts = "big"
                         andalso #dims ts = [IntInf.fromInt 16384, IntInf.fromInt 1024]
                         andalso #byteSize ts = payloadBytes
               | _ => false)
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "nn-bomb-bound",
      checks = [
        ("onnx-proto-depth-70", bomb1OnnxProtoDepth),
        ("onnx-tensor-dims-raw-mismatch", bomb2OnnxTensorDimsAndRaw),
        ("onnx-max-nodes-and-cycle", bomb3OnnxMaxNodesAndCycle),
        ("onnx-external-traversal", bomb4OnnxExternalTraversal),
        ("onnx-wire-varint-and-group", bomb5OnnxWireBombs),
        ("gguf-1e9-counts-and-2gib-string", bomb6GgufHugeCountsAndStrings),
        ("gguf-nested-array-depth-70", bomb7GgufNestedArrayDepth),
        ("gguf-alignment-rank-oob-block", bomb8GgufFormatAndQuantBombs),
        ("tokenizer-maxTokens-maxMerges-json", bomb9TokenizerBombs),
        ("checkpoint-safetensors-paramtree", bomb10CheckpointAndParamTreeBombs),
        ("streaming-inspect-64mib", bomb11Streaming64MiB)
      ]
    }
end

val () = NnBombBound.main ()

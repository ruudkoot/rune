(* Implements: ASN1_DOC *)
structure Asn1Doc : ASN1_DOC =
struct
  structure C = Asn1Cst
  type doc = C.doc
  type diff_stats = C.diff_stats

  fun parseBytes cfg bytes = C.DocBinary (C.parseBinary (cfg, bytes))
  fun parseDer bytes = parseBytes Asn1Config.der bytes
  fun parseBer bytes = parseBytes Asn1Config.ber bytes
  fun parsePemWith cfg text = C.parsePem (cfg, text)
  fun parsePem text = parsePemWith (Asn1Config.withPemMode Asn1Config.PemLenient Asn1Config.der) text
  fun parseFile cfg path = parseBytes (Asn1Config.withSourceName (SOME path) cfg) (Asn1Util.readAllBytes path)
  fun parsePemFile cfg path = parsePemWith (Asn1Config.withSourceName (SOME path) cfg) (Asn1Util.readAllText path)

  fun fromTlv t =
    C.DocBinary {source = Word8Vector.fromList [], root = C.cstFromTlv t, inserted = 0, deleted = 0}

  fun fromPemBlocks blocks =
    let
      val items =
        List.map (fn blk : Asn1.pem_block =>
          (Asn1Util.pemValidateLabel (#label blk, 1);
           C.PemEntry {
             label = #label blk,
             headers = #headers blk,
             rawText = NONE,
             lineWidth = 64,
             lineEnding = "\n",
             binDoc = C.parseBinary (Asn1Config.ber, #bytes blk)
           })) blocks
    in
      C.DocPem {originalLen = 0, items = items, inserted = 0, deleted = 0}
    end

  fun isPem (C.DocPem _) = true
    | isPem (C.DocBinary _) = false

  fun pemEntries items =
    List.mapPartial (fn C.PemEntry e => SOME e | C.PemTrivia _ => NONE) items

  fun toBytes d =
    case d of
        C.DocBinary bd => C.emitBinary bd
      | C.DocPem {items, ...} =>
          (case pemEntries items of
               [only] => C.emitBinary (#binDoc only)
             | _ => C.cstFail (Asn1Pos.Serialization, "E_MULTI_PEM", "cannot emit multi-block PEM as single binary", 0))

  val toPem = C.emitPem

  fun toTlv d =
    case d of
        C.DocBinary {root, ...} => C.cstToTlv root
      | C.DocPem {items, ...} =>
          (case pemEntries items of
               [only] => C.cstToTlv (#root (#binDoc only))
             | _ => C.cstFail (Asn1Pos.Serialization, "E_MULTI_PEM", "cannot project multi-block PEM to single TLV", 0))

  fun splitPemPath p =
    case Asn1Path.segments p of
        Asn1Path.PemIndex idx :: rest => (idx, rest)
      | segs => (0, segs)

  fun getPemEntry (items, targetIdx) =
    let
      fun lp (_, []) = NONE
        | lp (k, C.PemEntry e :: rest) = if k = targetIdx then SOME e else lp (k + 1, rest)
        | lp (k, C.PemTrivia _ :: rest) = lp (k, rest)
    in lp (0, items) end

  fun mapPemEntry (items, targetIdx, f) =
    let
      fun lp (_, []) = C.cstFail (Asn1Pos.Path, "E_PEM_INDEX", "PEM block index out of range", 0)
        | lp (k, C.PemEntry e :: rest) =
            if k = targetIdx then C.PemEntry (f e) :: rest
            else C.PemEntry e :: lp (k + 1, rest)
        | lp (k, C.PemTrivia t :: rest) = C.PemTrivia t :: lp (k, rest)
    in lp (0, items) end

  fun rawSlice (d, p) =
    case d of
        C.DocBinary {source, root, ...} =>
          Option.map (fn nd => C.emitNode (source, nd)) (C.getCstAt (Asn1Path.segments p, root))
      | C.DocPem {items, ...} =>
          let val (idx, rest) = splitPemPath p
          in
            case getPemEntry (items, idx) of
                NONE => NONE
              | SOME e =>
                  let val {source, root, ...} = #binDoc e
                  in Option.map (fn nd => C.emitNode (source, nd)) (C.getCstAt (rest, root)) end
          end

  fun get (d, p) =
    case d of
        C.DocBinary {root, ...} => Option.map C.cstToTlv (C.getCstAt (Asn1Path.segments p, root))
      | C.DocPem {items, ...} =>
          let val (idx, rest) = splitPemPath p
          in
            case getPemEntry (items, idx) of
                NONE => NONE
              | SOME e => Option.map C.cstToTlv (C.getCstAt (rest, #root (#binDoc e)))
          end

  fun diffStats d =
    case d of
        C.DocBinary bd => C.statsOfBinary bd
      | C.DocPem {items, inserted, deleted, ...} =>
          let
            val emitted = size (toPem d)
            fun addItem (it, (p, r, i, del)) =
              case it of
                  C.PemTrivia s => (p + size s, r, i, del)
                | C.PemEntry {rawText = SOME s, ...} => (p + size s, r, i, del)
                | C.PemEntry {rawText = NONE, binDoc, ...} =>
                    let val st = C.statsOfBinary binDoc
                    in (p, r + Int.max (1, #rewrittenNodes st), i + #insertedNodes st, del + #deletedNodes st) end
            val (preserved, rewritten, insN, delN) = List.foldl addItem (0, 0, inserted, deleted) items
          in
            {totalBytes = emitted,
             preservedBytes = preserved,
             rewrittenNodes = rewritten,
             insertedNodes = insN,
             deletedNodes = delN}
          end

  fun editDoc (d, p, insDelta, delDelta, editBin) =
    case d of
        C.DocBinary {source, root, inserted, deleted} =>
          C.DocBinary {source = source, root = editBin (source, Asn1Path.segments p, root),
                       inserted = inserted + insDelta, deleted = deleted + delDelta}
      | C.DocPem {originalLen, items, inserted, deleted} =>
          let
            val (idx, rest) = splitPemPath p
            val items' = mapPemEntry (items, idx, fn e =>
              let
                val {source, root, inserted = bi, deleted = bd} = #binDoc e
                val root' = editBin (source, rest, root)
              in
                {label = #label e, headers = #headers e, rawText = NONE,
                 lineWidth = #lineWidth e, lineEnding = #lineEnding e,
                 binDoc = {source = source, root = root', inserted = bi + insDelta, deleted = bd + delDelta}}
              end)
          in C.DocPem {originalLen = originalLen, items = items', inserted = inserted, deleted = deleted} end

  fun setTlv (d, p, t) =
    editDoc (d, p, 0, 0, fn (_, segs, root) => C.updateCstAt (segs, root, fn _ => C.cstFromTlv t))

  fun setValue (d, p, v) = setTlv (d, p, Asn1.toTlv Asn1Config.der v)

  fun modifyTlv (d, p, f) =
    editDoc (d, p, 0, 0, fn (_, segs, root) => C.updateCstAt (segs, root, fn nd => C.cstFromTlv (f (C.cstToTlv nd))))

  fun delete (d, p) =
    editDoc (d, p, 0, 1, fn (_, segs, root) => C.deleteCstAt (segs, root))

  fun insertAt (d, parentPath, idx, t) =
    editDoc (d, parentPath, 1, 0, fn (_, segs, root) =>
      C.updateCstAt (segs, root, fn nd =>
        case nd of
            C.CstConstr {tag, indefinite, children, ...} =>
              let
                val n = length children
                val i = if idx < 0 then Int.max (0, n + idx + 1) else Int.min (n, idx)
                val front = List.take (children, i)
                val back = List.drop (children, i)
              in
                C.CstConstr {tag = tag, raw = NONE, indefinite = indefinite,
                             children = front @ [C.cstFromTlv t] @ back}
              end
          | C.CstPrim _ => C.cstFail (Asn1Pos.Path, "E_INSERT_PRIM", "cannot insert child into primitive TLV", 0)))

  fun appendChild (d, parentPath, t) = insertAt (d, parentPath, 1073741823, t)

  fun reencodeDerAt (d, p) =
    editDoc (d, p, 0, 0, fn (src, segs, root) => C.updateCstAt (segs, root, fn nd => C.reencodeNodeDer (src, nd)))

  (* ---- Multi-Block PEM Operations ---- *)

  fun pemBlockCount d =
    case d of
        C.DocBinary _ => 0
      | C.DocPem {items, ...} => length (pemEntries items)

  fun getPemBlock (d, idx) =
    case d of
        C.DocBinary _ => NONE
      | C.DocPem {items, ...} =>
          Option.map (fn e => {label = #label e, headers = #headers e, bytes = C.emitBinary (#binDoc e)})
            (getPemEntry (items, idx))

  fun setPemBlock (d, idx, blk : Asn1.pem_block) =
    case d of
        C.DocBinary _ => C.cstFail (Asn1Pos.Pem, "E_NOT_PEM", "document is not a PEM bundle", 0)
      | C.DocPem {originalLen, items, inserted, deleted} =>
          let
            val () = Asn1Util.pemValidateLabel (#label blk, 1)
            val items' = mapPemEntry (items, idx, fn e =>
              {label = #label blk, headers = #headers blk, rawText = NONE,
               lineWidth = #lineWidth e, lineEnding = #lineEnding e,
               binDoc = C.parseBinary (Asn1Config.ber, #bytes blk)})
          in C.DocPem {originalLen = originalLen, items = items', inserted = inserted, deleted = deleted} end

  fun appendPemBlock (d, blk : Asn1.pem_block) =
    case d of
        C.DocBinary _ => C.cstFail (Asn1Pos.Pem, "E_NOT_PEM", "document is not a PEM bundle", 0)
      | C.DocPem {originalLen, items, inserted, deleted} =>
          let
            val () = Asn1Util.pemValidateLabel (#label blk, 1)
            val entry = C.PemEntry {
              label = #label blk, headers = #headers blk, rawText = NONE,
              lineWidth = 64, lineEnding = "\n",
              binDoc = C.parseBinary (Asn1Config.ber, #bytes blk)
            }
          in C.DocPem {originalLen = originalLen, items = items @ [entry], inserted = inserted + 1, deleted = deleted} end

  fun deletePemBlock (d, idx) =
    case d of
        C.DocBinary _ => C.cstFail (Asn1Pos.Pem, "E_NOT_PEM", "document is not a PEM bundle", 0)
      | C.DocPem {originalLen, items, inserted, deleted} =>
          let
            fun drop (_, []) = C.cstFail (Asn1Pos.Path, "E_PEM_INDEX", "PEM block index out of range", 0)
              | drop (k, C.PemEntry e :: rest) =
                  if k = idx then rest else C.PemEntry e :: drop (k + 1, rest)
              | drop (k, C.PemTrivia t :: rest) = C.PemTrivia t :: drop (k, rest)
          in C.DocPem {originalLen = originalLen, items = drop (0, items), inserted = inserted, deleted = deleted + 1} end

  (* ---- Atomic File I/O ---- *)

  fun writeFile path d =
    case d of
        C.DocBinary _ => Asn1Util.writeBytesAtomic (path, toBytes d)
      | C.DocPem _ => Asn1Util.writeTextAtomic (path, toPem d)

  fun updateFile cfg path f =
    let
      val d0 = parseFile cfg path
      val d1 = f d0
      val st = diffStats d1
      val () = writeFile path d1
    in st end

  fun updatePemFile cfg path f =
    let
      val d0 = parsePemFile cfg path
      val d1 = f d0
      val st = diffStats d1
      val () = writeFile path d1
    in st end
end

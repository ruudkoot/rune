(* Internal lossless byte-span-preserving Concrete Syntax Tree for binary
   DER/BER/CER TLV files and multi-block RFC 7468 PEM bundles. *)
structure Asn1Cst =
struct
  datatype cst_node =
      CstPrim of {
        tag : Asn1Tag.tag,
        raw : (int * int) option, (* SOME (startOff, totalByteLen) into bin_doc.source when clean *)
        valBytes : Word8Vector.vector
      }
    | CstConstr of {
        tag : Asn1Tag.tag,
        raw : (int * int) option,
        indefinite : bool,
        children : cst_node list
      }

  type bin_doc = {
    source : Word8Vector.vector,
    root : cst_node,
    inserted : int,
    deleted : int
  }

  datatype pem_item =
      PemTrivia of string
    | PemEntry of {
        label : string,
        headers : (string * string) list,
        rawText : string option, (* SOME original verbatim text when clean *)
        lineWidth : int,
        lineEnding : string,
        binDoc : bin_doc
      }

  datatype doc =
      DocBinary of bin_doc
    | DocPem of {
        originalLen : int,
        items : pem_item list,
        inserted : int,
        deleted : int
      }

  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  fun cstFail (cat, code, msg, off) =
    raise Asn1Pos.Asn1Error {
      category = cat, code = code, message = msg,
      span = Asn1Pos.byteSpan (NONE, off, 1), context = NONE
    }

  (* Parse raw DER/BER/CER bytes into a byte-span-preserving `bin_doc`, validating via `Asn1Stream`. *)
  fun parseBinary (cfg, bytes) : bin_doc =
    let
      (* First validate every X.690 rule using `Asn1.parseTlvWith cfg bytes`. *)
      val _ = Asn1.parseTlvWith cfg bytes
      val n = Word8Vector.length bytes
      fun parseNode off =
        let
          val (tag, lenOff) = Asn1Tag.decodeTag (bytes, off)
          val () = if lenOff >= n then cstFail (Asn1Pos.Length, "E_CST_EOF", "truncated length", lenOff) else ()
          val b0 = Word8Vector.sub (bytes, lenOff)
        in
          if b0 = 0wx80 then
            (* Indefinite-length constructed *)
            let
              fun readKids cur acc =
                if cur + 1 < n andalso Word8Vector.sub (bytes, cur) = 0wx00
                   andalso Word8Vector.sub (bytes, cur + 1) = 0wx00 then
                  (List.rev acc, cur + 2)
                else
                  let val (ch, nxt) = parseNode cur
                  in readKids nxt (ch :: acc) end
              val (kids, endOff) = readKids (lenOff + 1) []
            in
              (CstConstr {tag = tag, raw = SOME (off, endOff - off), indefinite = true, children = kids}, endOff)
            end
          else
            let
              val (valLen, valOff) =
                if Word8.andb (b0, 0wx80) = 0wx00 then (Word8.toInt b0, lenOff + 1)
                else
                  let
                    val nOcts = Word8.toInt (Word8.andb (b0, 0wx7F))
                    val sl = Asn1Util.sliceBytes (bytes, lenOff + 1, nOcts)
                  in (IntInf.toInt (Asn1Util.decodeIntInfUnsigned sl), lenOff + 1 + nOcts) end
              val endOff = valOff + valLen
            in
              if #constructed tag then
                let
                  fun readKids cur acc =
                    if cur >= endOff then List.rev acc
                    else
                      let val (ch, nxt) = parseNode cur
                      in readKids nxt (ch :: acc) end
                  val kids = readKids valOff []
                in
                  (CstConstr {tag = tag, raw = SOME (off, endOff - off), indefinite = false, children = kids}, endOff)
                end
              else
                (CstPrim {tag = tag, raw = SOME (off, endOff - off),
                          valBytes = Asn1Util.sliceBytes (bytes, valOff, valLen)}, endOff)
            end
        end
      val (rootNode, _) = parseNode 0
    in
      {source = bytes, root = rootNode, inserted = 0, deleted = 0}
    end

  fun cstFromTlv t =
    case t of
        Asn1.TlvPrimitive {tag, bytes} =>
          CstPrim {tag = tag, raw = NONE, valBytes = bytes}
      | Asn1.TlvConstructed {tag, children} =>
          CstConstr {tag = tag, raw = NONE, indefinite = false, children = List.map cstFromTlv children}

  fun cstToTlv nd =
    case nd of
        CstPrim {tag, valBytes, ...} => Asn1.TlvPrimitive {tag = tag, bytes = valBytes}
      | CstConstr {tag, children, ...} => Asn1.TlvConstructed {tag = tag, children = List.map cstToTlv children}

  fun tagOfCst (CstPrim {tag, ...}) = tag
    | tagOfCst (CstConstr {tag, ...}) = tag

  fun emitNode (src, nd) : Word8Vector.vector =
    case nd of
        CstPrim {raw = SOME (off, len), ...} => Asn1Util.sliceBytes (src, off, len)
      | CstPrim {tag, raw = NONE, valBytes} =>
          let
            val buf = ByteBuf.new (Word8Vector.length valBytes + 16)
            val () = ByteBuf.pushBytes (buf, Asn1Tag.encodeTag tag)
            val () = Asn1Util.pushDefiniteLength (buf, Word8Vector.length valBytes)
            val () = ByteBuf.pushBytes (buf, valBytes)
          in ByteBuf.toVector buf end
      | CstConstr {raw = SOME (off, len), ...} => Asn1Util.sliceBytes (src, off, len)
      | CstConstr {tag, raw = NONE, indefinite, children} =>
          let
            val body = Word8Vector.concat (List.map (fn c => emitNode (src, c)) children)
            val buf = ByteBuf.new (Word8Vector.length body + 16)
            val () = ByteBuf.pushBytes (buf, Asn1Tag.encodeTag tag)
            val () =
              if indefinite then
                (ByteBuf.pushByte (buf, 0wx80);
                 ByteBuf.pushBytes (buf, body);
                 ByteBuf.pushByte (buf, 0wx00);
                 ByteBuf.pushByte (buf, 0wx00))
              else
                (Asn1Util.pushDefiniteLength (buf, Word8Vector.length body);
                 ByteBuf.pushBytes (buf, body))
          in ByteBuf.toVector buf end

  fun emitBinary ({source, root, ...} : bin_doc) = emitNode (source, root)

  fun statsOfBinary (bd as {root, inserted, deleted, ...} : bin_doc) : diff_stats =
    let
      val emitted = Word8Vector.length (emitBinary bd)
      fun walk nd =
        case nd of
            CstPrim {raw = SOME (_, len), ...} => (len, 0)
          | CstPrim {raw = NONE, ...} => (0, 1)
          | CstConstr {raw = SOME (_, len), ...} => (len, 0)
          | CstConstr {raw = NONE, children, ...} =>
              let
                val (u, r) =
                  List.foldl (fn (c, (u0, r0)) =>
                    let val (u1, r1) = walk c
                    in (u0 + u1, r0 + r1) end) (0, 0) children
              in (u, r + 1) end
      val (preserved, rewritten) = walk root
    in
      {totalBytes = emitted,
       preservedBytes = preserved,
       rewrittenNodes = rewritten,
       insertedNodes = inserted,
       deletedNodes = deleted}
    end

  (* ---- Lossless Multi-Block PEM CST Parser & Emitter ---- *)

  fun detectLineEnding s =
    let
      val n = size s
      fun lp i =
        if i >= n then "\n"
        else if String.sub (s, i) = #"\n" then
          if i > 0 andalso String.sub (s, i - 1) = #"\r" then "\r\n" else "\n"
        else lp (i + 1)
    in lp 0 end

  fun parsePem (cfg, text) : doc =
    let
      val () = Asn1Util.checkPemPreLimits (cfg, text)
      val n = size text
      val strict = Asn1Config.pemModeOf cfg = Asn1Config.PemStrict
      val eol = detectLineEnding text
      (* Scan lines with exact byte offsets `[lineStart, lineEndWithEol)` *)
      fun scanLines i acc =
        if i >= n then List.rev acc
        else
          let
            fun findLf j =
              if j >= n then n
              else if String.sub (text, j) = #"\n" then j + 1
              else findLf (j + 1)
            val nxt = findLf i
            val contentEnd =
              let
                val e1 = if nxt > i andalso String.sub (text, nxt - 1) = #"\n" then nxt - 1 else nxt
                val e2 = if e1 > i andalso String.sub (text, e1 - 1) = #"\r" then e1 - 1 else e1
              in e2 end
            val content = String.substring (text, i, contentEnd - i)
          in
            scanLines nxt ((i, nxt, content) :: acc)
          end
      val lines = scanLines 0 []
      fun parseOutside ([], trivStart, accRev) =
            let
              val accRev' =
                if trivStart < n then PemTrivia (String.substring (text, trivStart, n - trivStart)) :: accRev
                else accRev
            in List.rev accRev' end
        | parseOutside ((s, e, content) :: rest, trivStart, accRev) =
            let val trimmed = if strict then content else Ascii.trim content
            in
              case Asn1Util.pemParseBegin trimmed of
                  NONE => parseOutside (rest, trivStart, accRev)
                | SOME lbl =>
                    let
                      val () = Asn1Util.pemValidateLabel (lbl, 1)
                      val accRev1 =
                        if trivStart < s then PemTrivia (String.substring (text, trivStart, s - trivStart)) :: accRev
                        else accRev
                    in
                      parseInside (rest, s, lbl, [], [], false, accRev1)
                    end
            end
      and parseInside ([], _, lbl, _, _, _, _) =
            cstFail (Asn1Pos.Pem, "E_PEM_UNCLOSED", "unterminated PEM block '" ^ lbl ^ "'", 0)
        | parseInside ((s, e, content) :: rest, blkStart, lbl, hdrsRev, b64LinesRev, seenBody, accRev) =
            let val trimmed = if strict then content else Ascii.trim content
            in
              case Asn1Util.pemParseEnd trimmed of
                  SOME endLbl =>
                    if endLbl <> lbl then
                      cstFail (Asn1Pos.Pem, "E_PEM_MISMATCH", "mismatched PEM END label", s)
                    else
                      let
                        val rawText = String.substring (text, blkStart, e - blkStart)
                        val bodyLines = List.rev b64LinesRev
                        val width =
                          case bodyLines of
                              first :: _ :: _ => Int.max (4, size first)
                            | _ => 64
                        val blkEol = detectLineEnding rawText
                        val blk = Asn1Util.pemParseOne (cfg, rawText)
                        val binDoc = parseBinary (cfg, #bytes blk)
                        val entry = PemEntry {
                          label = lbl,
                          headers = List.rev hdrsRev,
                          rawText = SOME rawText,
                          lineWidth = width,
                          lineEnding = blkEol,
                          binDoc = binDoc
                        }
                      in
                        parseOutside (rest, e, entry :: accRev)
                      end
                | NONE =>
                    if trimmed = "" then
                      parseInside (rest, blkStart, lbl, hdrsRev, b64LinesRev, seenBody, accRev)
                    else if not seenBody andalso not strict andalso String.isSubstring ":" trimmed then
                      (case Asn1Util.pemParseHeaderLine trimmed of
                           SOME kv => parseInside (rest, blkStart, lbl, kv :: hdrsRev, b64LinesRev, false, accRev)
                         | NONE => parseInside (rest, blkStart, lbl, hdrsRev, trimmed :: b64LinesRev, true, accRev))
                    else
                      parseInside (rest, blkStart, lbl, hdrsRev, trimmed :: b64LinesRev, true, accRev)
            end
      val items = parseOutside (lines, 0, [])
      val hasAny = List.exists (fn PemEntry _ => true | _ => false) items
      val () = if not hasAny then cstFail (Asn1Pos.Pem, "E_PEM_NONE", "no PEM block found", 0) else ()
    in
      DocPem {originalLen = n, items = items, inserted = 0, deleted = 0}
    end

  fun emitPemItem item =
    case item of
        PemTrivia s => s
      | PemEntry {rawText = SOME s, ...} => s
      | PemEntry {label, headers, rawText = NONE, lineWidth, lineEnding, binDoc} =>
          let
            val emit : Asn1Config.emit_config = {
              indent = 2, width = 80, pemLineWidth = lineWidth,
              hexUppercase = true, resolveOidNames = true, lineEnding = lineEnding
            }
            val bytes = emitBinary binDoc
          in
            Asn1Util.pemEncodeBlock (emit, {label = label, headers = headers, bytes = bytes})
          end

  fun emitPem d =
    case d of
        DocPem {items, ...} => String.concat (List.map emitPemItem items)
      | DocBinary _ => cstFail (Asn1Pos.Serialization, "E_NOT_PEM", "document is binary DER/BER, not PEM", 0)

  (* ---- Path-Directed CST Surgery ---- *)

  fun resolveIndex (len, i) =
    let val idx = if i < 0 then len + i else i
    in if idx < 0 orelse idx >= len then NONE else SOME idx end

  fun getCstAt ([], nd) = SOME nd
    | getCstAt (Asn1Path.Index i :: rest, CstConstr {children, ...}) =
        (case resolveIndex (length children, i) of
             SOME idx => getCstAt (rest, List.nth (children, idx))
           | NONE => NONE)
    | getCstAt (Asn1Path.ByTag tg :: rest, CstConstr {children, ...}) =
        (case List.find (fn c => Asn1Tag.sameIdentity (tagOfCst c, tg)) children of
             SOME ch => getCstAt (rest, ch)
           | NONE => NONE)
    | getCstAt (Asn1Path.PemIndex 0 :: rest, nd) = getCstAt (rest, nd)
    | getCstAt _ = NONE

  fun updateCstAt (segs, nd, f) =
    case segs of
        [] => f nd
      | Asn1Path.PemIndex 0 :: rest => updateCstAt (rest, nd, f)
      | Asn1Path.Index i :: rest =>
          (case nd of
               CstConstr {tag, indefinite, children, ...} =>
                 (case resolveIndex (length children, i) of
                      SOME idx =>
                        let
                          fun repl _ [] = []
                            | repl k (c :: cs) =
                                if k = idx then updateCstAt (rest, c, f) :: cs
                                else c :: repl (k + 1) cs
                        in
                          CstConstr {tag = tag, raw = NONE, indefinite = indefinite, children = repl 0 children}
                        end
                    | NONE => cstFail (Asn1Pos.Path, "E_PATH_INDEX", "path index out of bounds", 0))
             | CstPrim _ => cstFail (Asn1Pos.Path, "E_PATH_PRIM", "cannot index into primitive TLV", 0))
      | Asn1Path.ByTag tg :: rest =>
          (case nd of
               CstConstr {tag, indefinite, children, ...} =>
                 let
                   fun repl [] = cstFail (Asn1Pos.Path, "E_PATH_TAG", "no child matching tag " ^ Asn1Tag.toString tg, 0)
                     | repl (c :: cs) =
                         if Asn1Tag.sameIdentity (tagOfCst c, tg) then updateCstAt (rest, c, f) :: cs
                         else c :: repl cs
                 in
                   CstConstr {tag = tag, raw = NONE, indefinite = indefinite, children = repl children}
                 end
             | CstPrim _ => cstFail (Asn1Pos.Path, "E_PATH_PRIM", "cannot match tag inside primitive TLV", 0))
      | _ => cstFail (Asn1Pos.Path, "E_PATH_NOT_CONCRETE", "update requires concrete Index/ByTag/PemIndex path", 0)

  fun deleteCstAt (segs, nd) =
    case segs of
        [] => cstFail (Asn1Pos.Path, "E_DELETE_ROOT", "cannot delete root TLV", 0)
      | [Asn1Path.Index i] =>
          (case nd of
               CstConstr {tag, indefinite, children, ...} =>
                 (case resolveIndex (length children, i) of
                      SOME idx =>
                        let
                          fun drop _ [] = []
                            | drop k (c :: cs) = if k = idx then cs else c :: drop (k + 1) cs
                        in CstConstr {tag = tag, raw = NONE, indefinite = indefinite, children = drop 0 children} end
                    | NONE => cstFail (Asn1Pos.Path, "E_PATH_INDEX", "delete index out of bounds", 0))
             | CstPrim _ => cstFail (Asn1Pos.Path, "E_PATH_PRIM", "cannot delete from primitive TLV", 0))
      | [Asn1Path.ByTag tg] =>
          (case nd of
               CstConstr {tag, indefinite, children, ...} =>
                 let
                   fun drop [] = cstFail (Asn1Pos.Path, "E_PATH_TAG", "tag not found for delete", 0)
                     | drop (c :: cs) = if Asn1Tag.sameIdentity (tagOfCst c, tg) then cs else c :: drop cs
                 in CstConstr {tag = tag, raw = NONE, indefinite = indefinite, children = drop children} end
             | CstPrim _ => cstFail (Asn1Pos.Path, "E_PATH_PRIM", "cannot delete from primitive TLV", 0))
      | s :: rest => updateCstAt ([s], nd, fn ch => deleteCstAt (rest, ch))

  fun reencodeNodeDer (_, nd) =
    let
      val tlv = cstToTlv nd
      val derTlv =
        (Asn1.toTlv Asn1Config.der (Asn1.fromTlv Asn1Config.ber tlv))
        handle Asn1Pos.Asn1Error _ => tlv
    in
      cstFromTlv derTlv
    end
end

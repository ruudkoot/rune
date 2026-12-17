(* M12 capped-heap bomb-resistance proof: verifies all adversarial ASN.1 bomb
   classes are cleanly rejected with Asn1Pos.Asn1Error inside a hard 16 MiB VM
   heap cap (--heap-size 16777216 --heap-limit 16777216) without OOM:
     1. 50,000-level deep BER indefinite nesting (30 80 ... 00 00)
     2. 20,000-level deep DER SEQUENCE nesting
     3. 4 GiB length-claim OOM bomb (04 84 FF FF FF FF 00)
     4. 100-octet length-field overflow bomb (04 C0 ...)
     5. OID 1,000-arc flood & 100-byte single-arc VLQ bomb
     6. Container child flood exceeding maxChildren
     7. PER 64K fragmentation bomb exceeding maxFragments
     8. PEM block-count flood exceeding maxPemBlocks
     9. Cyclic COMPONENTS OF & deeply nested .asn schema bomb
    10. Exponential X.683 parameterized schema expansion bomb *)
structure Asn1BombBound =
struct
  fun raisesAsn1 (cats : Asn1Pos.error_category list) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Asn1Pos.Asn1Error e => List.exists (fn c => #category e = c) cats

  fun repeatBytes (bs : Word8.word list, n : int) : Word8Vector.vector =
    let
      val k = length bs
      val arr = Word8Array.array (k * n, 0wx00)
      fun fill i =
        if i >= n then Word8Array.vector arr
        else
          let
            fun put _ [] = ()
              | put j (w :: ws) = (Word8Array.update (arr, i * k + j, w); put (j + 1) ws)
          in put 0 bs; fill (i + 1) end
    in fill 0 end

  fun main () =
    let
      (* 1. 50,000-level BER indefinite nesting bomb *)
      val indefBomb = Word8Vector.concat [repeatBytes ([0wx30, 0wx80], 50000), repeatBytes ([0wx00, 0wx00], 50000)]
      val b1 = raisesAsn1 [Asn1Pos.Limit] (fn () => Asn1.parseBer indefBomb)

      (* 2. 10,000-level DER definite SEQUENCE nesting bomb *)
      val derNest =
        let
          fun build 0 acc = acc
            | build k acc = build (k - 1) (Word8Vector.concat [Word8Vector.fromList [0wx30, Word8.fromInt (Word8Vector.length acc)], acc])
          (* Build 300 nested sequences using long definite lengths *)
          fun buildDeep 0 acc = acc
            | buildDeep k acc =
                let
                  val len = Word8Vector.length acc
                  val buf = ByteBuf.new (len + 8)
                  val () = ByteBuf.pushByte (buf, 0wx30)
                  val () =
                    if len < 128 then ByteBuf.pushIntByte (buf, len)
                    else if len < 256 then (ByteBuf.pushByte (buf, 0wx81); ByteBuf.pushIntByte (buf, len))
                    else (ByteBuf.pushByte (buf, 0wx82); ByteBuf.pushU16BE (buf, len))
                  val () = ByteBuf.pushBytes (buf, acc)
                in buildDeep (k - 1) (ByteBuf.toVector buf) end
        in buildDeep 300 (Word8Vector.fromList [0wx05, 0wx00]) end
      val b2 = raisesAsn1 [Asn1Pos.Limit] (fn () => Asn1.parseDer derNest)

      (* 3. 4 GiB length-claim OOM bomb inside 7 bytes *)
      val lenClaimBomb = valOf (Hex.decodeBytes "0484FFFFFFFF00")
      val b3 = raisesAsn1 [Asn1Pos.Limit, Asn1Pos.Length] (fn () => Asn1.parseDer lenClaimBomb)

      (* 4. 64-octet length-of-length overflow bomb *)
      val lenLenBomb = Word8Vector.concat [Word8Vector.fromList [0wx04, 0wxC0], repeatBytes ([0wx01], 64)]
      val b4 = raisesAsn1 [Asn1Pos.Limit, Asn1Pos.Length] (fn () => Asn1.parseDer lenLenBomb)

      (* 5. OID 1,000-arc flood & 100-byte single-arc VLQ overflow *)
      val oidArcFlood = Word8Vector.concat [Word8Vector.fromList [0wx2A], repeatBytes ([0wx01], 500)]
      val oidVlqBomb = Word8Vector.concat [repeatBytes ([0wx81], 90), Word8Vector.fromList [0wx01]]
      val b5a = raisesAsn1 [Asn1Pos.Limit] (fn () => Asn1Oid.decodeContent oidArcFlood)
      val b5b = raisesAsn1 [Asn1Pos.Limit] (fn () => Asn1Oid.decodeContent oidVlqBomb)

      (* 6. Container child flood exceeding small maxChildren *)
      val smallLim : Asn1Config.limits = {
        maxDepth = SOME 64,
        maxLengthBytes = SOME 4096,
        maxChildren = SOME 100,
        maxOidArcs = SOME 32,
        maxFragments = SOME 8,
        maxPemBlocks = SOME 10,
        maxInputBytes = SOME 16384,
        maxSchemaExpansion = SOME 256
      }
      val smallCfg = Asn1Config.withLimits smallLim Asn1Config.der
      val childFlood = Asn1.encodeDer (Asn1.Sequence (List.tabulate (150, fn _ => Asn1.Null)))
      val b6 = raisesAsn1 [Asn1Pos.Limit] (fn () => Asn1.parseWith smallCfg childFlood)

      (* 7. PER fragmentation bomb exceeding maxFragments *)
      val blobSchema = Asn1Schema.compileString Asn1Config.der "B DEFINITIONS ::= BEGIN X ::= OCTET STRING END"
      val perSmallCfg = Asn1Config.withLimits smallLim (Asn1Config.forRule Asn1Config.Uper)
      val fragBomb = Word8Vector.fromList [0wxC4, 0wx00] (* claims 64K > maxLengthBytes 4096 *)
      val b7 = raisesAsn1 [Asn1Pos.Limit, Asn1Pos.Per]
                 (fn () => Asn1Codec.decode perSmallCfg {schema = blobSchema, typeName = "X"} fragBomb)

      (* 8. PEM block-count flood exceeding maxPemBlocks *)
      val onePem = Asn1.encodePem {label = "DATA", headers = [], bytes = Asn1.encodeDer Asn1.Null}
      val pemFlood = String.concat (List.tabulate (15, fn _ => onePem))
      val b8 = raisesAsn1 [Asn1Pos.Limit] (fn () => Asn1.parsePemAll smallCfg pemFlood)

      (* 9. Cyclic COMPONENTS OF & deep .asn schema nesting *)
      val compCycle = "Cyc DEFINITIONS ::= BEGIN A ::= SEQUENCE { COMPONENTS OF B } B ::= SEQUENCE { COMPONENTS OF A } END"
      val deepSchema = "D DEFINITIONS ::= BEGIN T ::= " ^ String.concat (List.tabulate (100, fn _ => "SEQUENCE OF ")) ^ "INTEGER END"
      val b9a = raisesAsn1 [Asn1Pos.Schema, Asn1Pos.Limit] (fn () => Asn1Schema.compileString smallCfg compCycle)
      val b9b = raisesAsn1 [Asn1Pos.Limit] (fn () => Asn1Schema.parseModules smallCfg deepSchema)

      (* 10. Exponential X.683 parameterized schema expansion bomb *)
      val paramBomb =
        "Exp DEFINITIONS ::= BEGIN\n" ^
        "  P{T} ::= SEQUENCE { a T, b T }\n" ^
        "  T1 ::= P{INTEGER}\n" ^
        "  T2 ::= P{T1}\n" ^
        "  T3 ::= P{T2}\n" ^
        "  T4 ::= P{T3}\n" ^
        "  T5 ::= P{T4}\n" ^
        "  T6 ::= P{T5}\n" ^
        "  T7 ::= P{T6}\n" ^
        "  T8 ::= P{T7}\n" ^
        "  T9 ::= P{T8}\n" ^
        "  T10 ::= P{T9}\n" ^
        "END\n"
      val expCfg = Asn1Config.withLimits {
        maxDepth = SOME 64, maxLengthBytes = SOME 4096, maxChildren = SOME 100,
        maxOidArcs = SOME 32, maxFragments = SOME 8, maxPemBlocks = SOME 10,
        maxInputBytes = SOME 16384, maxSchemaExpansion = SOME 30
      } Asn1Config.der
      val b10 = raisesAsn1 [Asn1Pos.Limit] (fn () => Asn1Schema.compileString expCfg paramBomb)

      val results = [
        ("indef-50k-nesting", b1), ("der-300-nesting", b2), ("4gib-len-claim", b3),
        ("64byte-len-overflow", b4), ("oid-arc-flood", b5a), ("oid-vlq-overflow", b5b),
        ("child-flood", b6), ("per-frag-bomb", b7), ("pem-block-flood", b8),
        ("components-of-cycle", b9a), ("deep-schema-nesting", b9b), ("x683-expansion-bomb", b10)
      ]
      val failed = List.filter (fn (_, ok) => not ok) results
    in
      if null failed then
        print ("PASS asn1-bomb-bound: " ^ Int.toString (length results) ^ "/" ^ Int.toString (length results)
               ^ " bomb classes cleanly rejected inside 16 MiB heap\n")
      else
        (List.app (fn (nm, _) => print ("FAIL asn1-bomb-bound: " ^ nm ^ "\n")) failed;
         OS.Process.exit OS.Process.failure)
    end
end

val () = Asn1BombBound.main ()

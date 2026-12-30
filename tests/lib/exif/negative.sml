(* libraries: test/unit *)
(* Exif negative & security tests: exercises every error_code constructor,
   cyclic IFD chains and sub-IFD loops, 4096-entry limit boundary, integer
   overflow/truncation in field counts and offsets, invalid headers/byte-order,
   invalid APP1 prefixes, and set() range validation. *)
structure ExifNegativeTests =
struct
  val check = Expect.that

  fun hasCode expected (Exif.ExifError {code, ...}) = code = expected
    | hasCode _ _ = false

  fun toVec bs = Word8Vector.fromList (List.map Word8.fromInt bs)

  fun u16LE n = [n mod 256, (n div 256) mod 256]
  fun u32LE (w : Word32.word) =
    [Word32.toInt (Word32.andb (w, 0wxFF)),
     Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF)),
     Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF)),
     Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))]

  fun hdrLE ifd0Off = [0x49, 0x49, 0x2A, 0x00] @ u32LE (Word32.fromInt ifd0Off)

  fun entryLE (tag, ftype, countW, valOrOffW) =
    u16LE tag @ u16LE ftype @ u32LE countW @ u32LE valOrOffW

  fun testTruncatedAndMalformedHeaders () =
    (Expect.raises ("empty buffer -> TruncatedData", hasCode Exif.TruncatedData,
       fn () => Exif.parse (toVec []));
     Expect.raises ("4-byte header -> TruncatedData", hasCode Exif.TruncatedData,
       fn () => Exif.parse (toVec [0x49, 0x49, 0x2A, 0x00]));
     Expect.raises ("7-byte header -> TruncatedData", hasCode Exif.TruncatedData,
       fn () => Exif.parse (toVec [0x49, 0x49, 0x2A, 0x00, 0x08, 0x00, 0x00]));
     Expect.raises ("bad byte order 'XX' -> InvalidByteOrder", hasCode Exif.InvalidByteOrder,
       fn () => Exif.parse (toVec [0x58, 0x58, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08]));
     Expect.raises ("mixed byte order 'IM' -> InvalidByteOrder", hasCode Exif.InvalidByteOrder,
       fn () => Exif.parse (toVec [0x49, 0x4D, 0x2A, 0x00, 0x08, 0x00, 0x00, 0x00]));
     Expect.raises ("BigTIFF magic 43 -> InvalidHeader", hasCode Exif.InvalidHeader,
       fn () => Exif.parse (toVec [0x49, 0x49, 0x2B, 0x00, 0x08, 0x00, 0x00, 0x00]));
     Expect.raises ("swapped magic on 'II' -> InvalidHeader", hasCode Exif.InvalidHeader,
       fn () => Exif.parse (toVec [0x49, 0x49, 0x00, 0x2A, 0x08, 0x00, 0x00, 0x00]));
     Expect.raises ("truncated IFD0 entry count (1 byte) -> TruncatedData", hasCode Exif.TruncatedData,
       fn () => Exif.parse (toVec (hdrLE 8 @ [0x00])));
     Expect.raises ("truncated IFD0 entries -> TruncatedData", hasCode Exif.TruncatedData,
       fn () => Exif.parse (toVec (hdrLE 8 @ u16LE 2 @ entryLE (0x0112, 3, 0w1, 0w1))));
     Expect.raises ("truncated IFD0 nextIfdOffset -> TruncatedData", hasCode Exif.TruncatedData,
       fn () => Exif.parse (toVec (hdrLE 8 @ u16LE 0 @ [0x00, 0x00]))))

  fun testInvalidOffsetsAndOverflowCounts () =
    (Expect.raises ("IFD0 offset 0 -> InvalidOffset", hasCode Exif.InvalidOffset,
       fn () => Exif.parse (toVec (hdrLE 0 @ [0, 0, 0, 0, 0, 0])));
     Expect.raises ("IFD0 offset 4 (< 8) -> InvalidOffset", hasCode Exif.InvalidOffset,
       fn () => Exif.parse (toVec (hdrLE 4 @ [0, 0, 0, 0, 0, 0])));
     Expect.raises ("IFD0 offset == len -> InvalidOffset", hasCode Exif.InvalidOffset,
       fn () => Exif.parse (toVec (hdrLE 8)));
     Expect.raises ("IFD0 offset 0xFFFFFFFF -> InvalidOffset", hasCode Exif.InvalidOffset,
       fn () => Exif.parse (toVec ([0x49, 0x49, 0x2A, 0x00] @ u32LE 0wxFFFFFFFF @ [0, 0])));
     (* Out-of-line value with offset < 8 *)
     Expect.raises ("out-of-line value offset 4 -> InvalidOffset", hasCode Exif.InvalidOffset,
       fn () => Exif.parse (toVec (
         hdrLE 8 @ u16LE 1 @ entryLE (0x010F, 2, 0w10, 0w4) @ u32LE 0w0)));
     (* Out-of-line value offset >= len *)
     Expect.raises ("out-of-line value offset past EOF -> InvalidOffset", hasCode Exif.InvalidOffset,
       fn () => Exif.parse (toVec (
         hdrLE 8 @ u16LE 1 @ entryLE (0x010F, 2, 0w10, 0w999) @ u32LE 0w0)));
     (* Out-of-line value valid start, truncated end *)
     Expect.raises ("out-of-line value extends past EOF -> TruncatedData", hasCode Exif.TruncatedData,
       fn () => Exif.parse (toVec (
         hdrLE 8 @ u16LE 1 @ entryLE (0x010F, 2, 0w10, 0w26) @ u32LE 0w0 @ [0x41, 0x42, 0x43, 0x44])));
     (* Huge count = 0xFFFFFFFF on RATIONAL (8B) that would overflow 32-bit multiplication *)
     Expect.raises ("RATIONAL count 0xFFFFFFFF -> TruncatedData", hasCode Exif.TruncatedData,
       fn () => Exif.parse (toVec (
         hdrLE 8 @ u16LE 1 @ entryLE (0x011A, 5, 0wxFFFFFFFF, 0w8) @ u32LE 0w0)));
     (* Sub-IFD pointer 0x8769 with offset 0 or past EOF *)
     Expect.raises ("ExifIFD pointer offset 0 -> InvalidOffset", hasCode Exif.InvalidOffset,
       fn () => Exif.parse (toVec (
         hdrLE 8 @ u16LE 1 @ entryLE (0x8769, 4, 0w1, 0w0) @ u32LE 0w0)));
     Expect.raises ("GPSIFD pointer offset past EOF -> InvalidOffset", hasCode Exif.InvalidOffset,
       fn () => Exif.parse (toVec (
         hdrLE 8 @ u16LE 1 @ entryLE (0x8825, 4, 0w1, 0w500) @ u32LE 0w0)));
     (* IFD0 nextIfdOffset < 8 *)
     Expect.raises ("IFD0 nextIfdOffset 4 -> InvalidOffset", hasCode Exif.InvalidOffset,
       fn () => Exif.parse (toVec (hdrLE 8 @ u16LE 0 @ u32LE 0w4))))

  fun testCyclicIfds () =
    ( (* 1. IFD0 self-loop via nextIfdOffset = 8 *)
     Expect.raises ("IFD0 nextIfd self-loop -> CyclicIfd", hasCode Exif.CyclicIfd,
       fn () => Exif.parse (toVec (hdrLE 8 @ u16LE 0 @ u32LE 0w8)));
     (* 2. 2-node next-IFD cycle: IFD0 (8) -> IFD1 (14) -> IFD0 (8) *)
     Expect.raises ("IFD0 -> IFD1 -> IFD0 -> CyclicIfd", hasCode Exif.CyclicIfd,
       fn () => Exif.parse (toVec (
         hdrLE 8 @
         u16LE 0 @ u32LE 0w14 @
         u16LE 0 @ u32LE 0w8)));
     (* 3. 3-node next-IFD cycle: IFD0 (8) -> IFD1 (14) -> IFD2 (20) -> IFD1 (14) *)
     Expect.raises ("IFD0 -> IFD1 -> IFD2 -> IFD1 -> CyclicIfd", hasCode Exif.CyclicIfd,
       fn () => Exif.parse (toVec (
         hdrLE 8 @
         u16LE 0 @ u32LE 0w14 @
         u16LE 0 @ u32LE 0w20 @
         u16LE 0 @ u32LE 0w14)));
     (* 4. ExifIFD pointer 0x8769 points back to IFD0 (8) *)
     Expect.raises ("ExifIFD 0x8769 -> IFD0 loop -> CyclicIfd", hasCode Exif.CyclicIfd,
       fn () => Exif.parse (toVec (
         hdrLE 8 @ u16LE 1 @ entryLE (0x8769, 4, 0w1, 0w8) @ u32LE 0w0)));
     (* 5. InteropIFD pointer 0xA005 inside ExifIFD (26) points back to ExifIFD (26) *)
     Expect.raises ("InteropIFD 0xA005 -> ExifIFD loop -> CyclicIfd", hasCode Exif.CyclicIfd,
       fn () => Exif.parse (toVec (
         hdrLE 8 @
         u16LE 1 @ entryLE (0x8769, 4, 0w1, 0w26) @ u32LE 0w0 @
         u16LE 1 @ entryLE (0xA005, 4, 0w1, 0w26) @ u32LE 0w0)));
     (* 6. Duplicate sub-IFD target: both 0x8769 and 0x8825 point to offset 38 *)
     Expect.raises ("ExifIFD and GPSIFD pointing to same offset -> CyclicIfd", hasCode Exif.CyclicIfd,
       fn () => Exif.parse (toVec (
         hdrLE 8 @
         u16LE 2 @
         entryLE (0x8769, 4, 0w1, 0w38) @
         entryLE (0x8825, 4, 0w1, 0w38) @
         u32LE 0w0 @
         u16LE 0 @ u32LE 0w0)));
     (* 7. 2-hop cycle on ExifIFD nextIfdOffset: IFD0 (8) -> ExifIFD (26) -> Extra (32) -> Extra (32) *)
     Expect.raises ("ExifIFD nextIfd 2-hop self-loop -> CyclicIfd", hasCode Exif.CyclicIfd,
       fn () => Exif.parse (toVec (
         hdrLE 8 @
         u16LE 1 @ entryLE (0x8769, 4, 0w1, 0w26) @ u32LE 0w0 @
         u16LE 0 @ u32LE 0w32 @
         u16LE 0 @ u32LE 0w32))))

  fun makeNEntryIfdPayload (n0, n1) =
    let
      val ifd0Size = 6 + 12 * n0
      val ifd1Off = 8 + ifd0Size
      val total = 8 + ifd0Size + (if n1 > 0 then 6 + 12 * n1 else 0)
      val arr = Word8Array.array (total, 0w0)
      fun putU16 (off, v) =
        (Word8Array.update (arr, off, Word8.fromInt (v mod 256));
         Word8Array.update (arr, off + 1, Word8.fromInt ((v div 256) mod 256)))
      fun putU32 (off, v) =
        (Word8Array.update (arr, off, Word8.fromInt (v mod 256));
         Word8Array.update (arr, off + 1, Word8.fromInt ((v div 256) mod 256));
         Word8Array.update (arr, off + 2, Word8.fromInt ((v div 65536) mod 256));
         Word8Array.update (arr, off + 3, Word8.fromInt ((v div 16777216) mod 256)))
      fun fillIfd (base, count, nextOff) =
        let
          val () = putU16 (base, count)
          fun go i =
            if i >= count then ()
            else
              let val off = base + 2 + i * 12
              in
                putU16 (off, i + 1); (* unique tag 1..count *)
                putU16 (off + 2, 3); (* SHORT *)
                putU32 (off + 4, 1); (* count = 1 *)
                putU16 (off + 8, i mod 256);
                go (i + 1)
              end
        in
          go 0;
          putU32 (base + 2 + count * 12, nextOff)
        end
    in
      Word8Array.update (arr, 0, 0wx49);
      Word8Array.update (arr, 1, 0wx49);
      putU16 (2, 42);
      putU32 (4, 8);
      fillIfd (8, n0, if n1 > 0 then ifd1Off else 0);
      if n1 > 0 then fillIfd (ifd1Off, n1, 0) else ();
      Word8Array.vector arr
    end

  fun testEntryLimits () =
    ( (* Claiming 4097 entries even in a tiny buffer fails immediately with LimitExceeded *)
     Expect.raises ("IFD0 claiming 4097 entries -> LimitExceeded", hasCode Exif.LimitExceeded,
       fn () => Exif.parse (toVec (hdrLE 8 @ u16LE 4097 @ u32LE 0w0)));
     (* Exact boundary: 2048 in IFD0 + 2048 in IFD1 = 4096 succeeds *)
     let
       val ok4096 = Exif.parse (makeNEntryIfdPayload (2048, 2048))
     in
       check ("4096 total entries (2048 + 2048) accepted",
         List.length (Exif.entries ok4096) = 4096)
     end;
     (* Exceeding across two IFDs: 2049 + 2048 = 4097 fails with LimitExceeded *)
     Expect.raises ("4097 total entries (2049 + 2048) -> LimitExceeded", hasCode Exif.LimitExceeded,
       fn () => Exif.parse (makeNEntryIfdPayload (2049, 2048)));
     (* Overlapping-offset amplification bomb: 100 entries each reading the same 2000-byte slice *)
     let
       val nEntries = 100
       val dataOff = 8 + 2 + nEntries * 12 + 4
       val payloadBytes = 2000
       val bombEntries = List.concat (List.tabulate (nEntries, fn i =>
         entryLE (0x1000 + i, 1, Word32.fromInt payloadBytes, Word32.fromInt dataOff)))
       val bomb = toVec (hdrLE 8 @ u16LE nEntries @ bombEntries @ u32LE 0w0 @ List.tabulate (payloadBytes, fn _ => 0))
     in
       Expect.raises ("overlapping-offset amplification bomb -> LimitExceeded", hasCode Exif.LimitExceeded,
         fn () => Exif.parse bomb)
     end;
     (* Empty-IFD chain DoS: 1025 zero-entry IFDs linked via nextIfdOffset *)
     let
       val nIfds = 1025
       val total = 8 + nIfds * 6
       val arr = Word8Array.array (total, 0w0)
       fun putU32 (off, v) =
         (Word8Array.update (arr, off, Word8.fromInt (v mod 256));
          Word8Array.update (arr, off + 1, Word8.fromInt ((v div 256) mod 256));
          Word8Array.update (arr, off + 2, Word8.fromInt ((v div 65536) mod 256));
          Word8Array.update (arr, off + 3, Word8.fromInt ((v div 16777216) mod 256)))
       fun fill i =
         if i >= nIfds then ()
         else
           let
             val base = 8 + i * 6
             val nextOff = if i + 1 < nIfds then base + 6 else 0
           in
             putU32 (base + 2, nextOff);
             fill (i + 1)
           end
     in
       Word8Array.update (arr, 0, 0wx49);
       Word8Array.update (arr, 1, 0wx49);
       Word8Array.update (arr, 2, 0wx2A);
       putU32 (4, 8);
       fill 0;
       Expect.raises ("1025 empty-IFD chain -> LimitExceeded", hasCode Exif.LimitExceeded,
         fn () => Exif.parse (Word8Array.vector arr))
     end)

  fun testApp1PrefixAndSetValidation () =
    (Expect.raises ("empty APP1 -> InvalidApp1Prefix", hasCode Exif.InvalidApp1Prefix,
       fn () => Exif.parseApp1 (Byte.stringToBytes ""));
     Expect.raises ("5-byte APP1 -> InvalidApp1Prefix", hasCode Exif.InvalidApp1Prefix,
       fn () => Exif.parseApp1 (Byte.stringToBytes "Exif\000"));
     Expect.raises ("wrong case APP1 -> InvalidApp1Prefix", hasCode Exif.InvalidApp1Prefix,
       fn () => Exif.parseApp1 (Byte.stringToBytes "EXIF\000\000II*\000\008\000\000\000\000\000\000\000\000\000"));
     Expect.raises ("XMP APP1 -> InvalidApp1Prefix", hasCode Exif.InvalidApp1Prefix,
       fn () => Exif.parseApp1 (Byte.stringToBytes "http://ns.adobe.com/xap/1.0/\000"));
     (* Inner TIFF error offset is shifted by +6 in parseApp1 *)
     let
       val badApp1 = Byte.stringToBytes "Exif\000\000II\000\000\008\000\000\000"
       val shiftedOk =
         (ignore (Exif.parseApp1 badApp1); false)
         handle Exif.ExifError {code = Exif.InvalidHeader, offset = SOME 8, ...} => true
              | _ => false
     in
       check ("parseApp1 shifts inner TIFF error offset by +6", shiftedOk)
     end;
     (* set() validates tag and integer bounds *)
     Expect.raises ("tag < 0 -> InvalidHeader", hasCode Exif.InvalidHeader,
       fn () => Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = ~1, value = Exif.Ascii "x"}));
     Expect.raises ("tag > 65535 -> InvalidHeader", hasCode Exif.InvalidHeader,
       fn () => Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 65536, value = Exif.Ascii "x"}));
     Expect.raises ("Shorts < 0 -> InvalidHeader", hasCode Exif.InvalidHeader,
       fn () => Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 1, value = Exif.Shorts (Vector.fromList [~1])}));
     Expect.raises ("Shorts > 65535 -> InvalidHeader", hasCode Exif.InvalidHeader,
       fn () => Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 1, value = Exif.Shorts (Vector.fromList [65536])}));
     Expect.raises ("SBytes < ~128 -> InvalidHeader", hasCode Exif.InvalidHeader,
       fn () => Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 1, value = Exif.SBytes (Vector.fromList [~129])}));
     Expect.raises ("SBytes > 127 -> InvalidHeader", hasCode Exif.InvalidHeader,
       fn () => Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 1, value = Exif.SBytes (Vector.fromList [128])}));
     Expect.raises ("SShorts < ~32768 -> InvalidHeader", hasCode Exif.InvalidHeader,
       fn () => Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 1, value = Exif.SShorts (Vector.fromList [~32769])}));
     Expect.raises ("SShorts > 32767 -> InvalidHeader", hasCode Exif.InvalidHeader,
       fn () => Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 1, value = Exif.SShorts (Vector.fromList [32768])}));
     (* Public decodeField/encodeField bounds & value validation *)
     Expect.raises ("decodeField negative count -> TruncatedData", hasCode Exif.TruncatedData,
       fn () => Exif.decodeField Exif.LittleEndian {fieldType = 1, count = ~1, bytes = toVec [1, 2, 3, 4], offset = 0});
     Expect.raises ("decodeField negative offset -> TruncatedData", hasCode Exif.TruncatedData,
       fn () => Exif.decodeField Exif.LittleEndian {fieldType = 1, count = 1, bytes = toVec [1, 2, 3, 4], offset = ~1});
     Expect.raises ("decodeField truncated span -> TruncatedData", hasCode Exif.TruncatedData,
       fn () => Exif.decodeField Exif.LittleEndian {fieldType = 3, count = 3, bytes = toVec [1, 2, 3, 4], offset = 0});
     check ("decodeField unknown fieldType returns NONE",
       Exif.decodeField Exif.LittleEndian {fieldType = 99, count = 1, bytes = toVec [1, 2], offset = 0} = NONE);
     Expect.raises ("encodeField Shorts out of range -> InvalidHeader", hasCode Exif.InvalidHeader,
       fn () => Exif.encodeField Exif.LittleEndian (Exif.Shorts (Vector.fromList [70000])));
     Expect.raises ("encodeField SBytes out of range -> InvalidHeader", hasCode Exif.InvalidHeader,
       fn () => Exif.encodeField Exif.LittleEndian (Exif.SBytes (Vector.fromList [~200])));
     Expect.raises ("encodeField SShorts out of range -> InvalidHeader", hasCode Exif.InvalidHeader,
       fn () => Exif.encodeField Exif.BigEndian (Exif.SShorts (Vector.fromList [40000]))))

  val tests =
    Test.describe "exif/negative"
      [Test.it "truncated-and-malformed-headers" testTruncatedAndMalformedHeaders,
       Test.it "invalid-offsets-and-overflow-counts" testInvalidOffsetsAndOverflowCounts,
       Test.it "cyclic-ifds" testCyclicIfds,
       Test.it "entry-limits" testEntryLimits,
       Test.it "app1-prefix-and-set-validation" testApp1PrefixAndSetValidation]
end

structure ExifNegativeMain =
  Main (struct val name = "exif/negative" val tests = ExifNegativeTests.tests end)
val () = ExifNegativeMain.main ()

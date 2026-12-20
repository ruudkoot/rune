(* M13 capped-heap bomb-resistance proof for lib/language/lisp (ClFasl, B9):
   verifies implausible CBitVec and list/vector length claims in "RLF1" FASL
   binaries are rejected immediately against remaining input bytes inside a
   hard 16 MiB VM heap cap (--heap-size 16777216 --heap-limit 16777216) without
   OOM pre-allocation. *)
structure LispBombBound =
struct
  fun checkReject (label : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn ClFasl.FaslError _ => true | _ => false
    }

  fun mkUnitWithLiteral (lit : ClCore.const_datum) : Word8Vector.vector =
    ClFasl.encode {
      version = ClFasl.formatVersion,
      sourceFile = "",
      package = NONE,
      symbols = [],
      literals = [lit],
      loadTimeValues = [],
      macros = [],
      payload = ClFasl.CorePayload {
        package = NONE,
        decls = [],
        init = ClCore.Lit ClCore.CNil
      }
    }

  fun patchU32BE (bv : Word8Vector.vector, off : int, w : Word32.word) : Word8Vector.vector =
    let
      val arr = Word8Array.tabulate (Word8Vector.length bv, fn i => Word8Vector.sub (bv, i))
      val () = Binary.setU32BE (arr, off, w)
    in
      Word8Array.vector arr
    end

  fun testRoundTripSanity () : bool =
    let
      val bits = Vector.fromList [true, false, true, true]
      val bv = mkUnitWithLiteral (ClCore.CBitVec bits)
      val u = ClFasl.decode bv
    in
      case #literals u of
        [ClCore.CBitVec bs] => Vector.length bs = 4 andalso Vector.sub (bs, 0) andalso not (Vector.sub (bs, 1))
      | _ => false
    end

  fun testCBitVecPreAllocBomb () : bool =
    let
      (* Layout of mkUnitWithLiteral (CBitVec [true]):
           0..3: "RLF1"
           4..7: version=1
           8..11: sourceFile len=0
           12: package=NONE (0)
           13..16: symbols len=0
           17..20: literals len=1
           21: const tag=12 (CBitVec)
           22..25: CBitVec bit count (patch to 0x10000000 = 268M entries!) *)
      val valid = mkUnitWithLiteral (ClCore.CBitVec (Vector.fromList [true]))
      val bomb = patchU32BE (valid, 22, 0wx10000000)
    in
      checkReject ("clfasl-cbitvec-256m-bomb", fn () => ClFasl.decode bomb)
    end

  fun testRListAndRVecBomb () : bool =
    let
      val valid = mkUnitWithLiteral (ClCore.CVec (Vector.fromList [ClCore.CNil]))
      (* Patch symbols list length at offset 13 to 0x10000000 *)
      val symbolsBomb = patchU32BE (valid, 13, 0wx10000000)
      (* Patch literals list length at offset 17 to 0x10000000 *)
      val literalsBomb = patchU32BE (valid, 17, 0wx10000000)
      (* Patch CVec length at offset 22 to 0x10000000 *)
      val vecBomb = patchU32BE (valid, 22, 0wx10000000)
    in
      checkReject ("clfasl-symbols-rlist-bomb", fn () => ClFasl.decode symbolsBomb)
      andalso checkReject ("clfasl-literals-rlist-bomb", fn () => ClFasl.decode literalsBomb)
      andalso checkReject ("clfasl-cvec-rvec-bomb", fn () => ClFasl.decode vecBomb)
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "lisp-bomb-bound",
      checks = [
        ("clfasl-roundtrip", testRoundTripSanity),
        ("clfasl-cbitvec-bomb", testCBitVecPreAllocBomb),
        ("clfasl-rlist-bombs", testRListAndRVecBomb)
      ]
    }
end

val () = LispBombBound.main ()

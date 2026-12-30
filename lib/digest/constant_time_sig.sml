(* Constant-time byte-sequence comparison and branchless selection primitives
   avoiding early-exit and secret-dependent branch timing leaks.

   Area: Cryptography and digests *)
signature CONSTANT_TIME =
sig
  (* `equal (a, b)` tests byte-string equality in time proportional to `String.size b`, inspecting every byte without early exit.

     Example: `ConstantTime.equal ("abc", "abc") andalso not (ConstantTime.equal ("abc", "abd"))` *)
  val equal : string * string -> bool

  (* `equalBytes (a, b)` tests `Word8Vector.vector` equality in time proportional to `Word8Vector.length b`, inspecting every byte without early exit. *)
  val equalBytes : Word8Vector.vector * Word8Vector.vector -> bool

  (* `isZeroByte b` returns `0w1` if `b = 0w0`, else `0w0`, without secret-dependent branches.

     Example: `ConstantTime.isZeroByte 0w0 = 0w1 andalso ConstantTime.isZeroByte 0w7 = 0w0` *)
  val isZeroByte : Word8.word -> Word8.word

  (* `isZeroInt n` returns `1` if `n = 0`, else `0` without secret-dependent branches.

     Example: `ConstantTime.isZeroInt 0 = 1 andalso ConstantTime.isZeroInt 5 = 0` *)
  val isZeroInt : int -> int

  (* `isNonZeroInt n` returns `1` if `n <> 0`, else `0`.

     Example: `ConstantTime.isNonZeroInt 0 = 0 andalso ConstantTime.isNonZeroInt 3 = 1` *)
  val isNonZeroInt : int -> int

  (* `selectByte (cond, a, b)` returns `a` when `cond <> 0w0` and `b` when `cond = 0w0`, without secret-dependent branches.

     Example: `ConstantTime.selectByte (0w1, 0wxAA, 0wx55) = 0wxAA andalso ConstantTime.selectByte (0w0, 0wxAA, 0wx55) = 0wx55` *)
  val selectByte : Word8.word * Word8.word * Word8.word -> Word8.word

  (* `selectWord32 (cond, a, b)` returns `a` when `cond <> 0w0` and `b` when `cond = 0w0`, without secret-dependent branches.

     Example: `ConstantTime.selectWord32 (0w1, 0w10, 0w20) = 0w10` *)
  val selectWord32 : Word32.word * Word32.word * Word32.word -> Word32.word

  (* `selectWord64 (cond, a, b)` returns `a` when `cond <> 0w0` and `b` when `cond = 0w0`, without secret-dependent branches.

     Example: `ConstantTime.selectWord64 (0w0, 0w10, 0w20) = 0w20` *)
  val selectWord64 : Word64.word * Word64.word * Word64.word -> Word64.word

  (* `lessThanU32 (a, b)` returns `0w1` if unsigned `a < b`, else `0w0`.

     Example: `ConstantTime.lessThanU32 (0w3, 0w5) = 0w1 andalso ConstantTime.lessThanU32 (0w5, 0w5) = 0w0` *)
  val lessThanU32 : Word32.word * Word32.word -> Word32.word
end

(* R6RS `(rnrs bytevectors)` and R7RS bytevector operations: explicit and native
   endianness, u8..u64/s8..s64, arbitrary-width uint/sint, IEEE-754
   single/double floats, and UTF-8/UTF-16/UTF-32 string transcoding
   (docs/plans/language/scheme.md, M7).

   Area: Compiler and languages *)
signature SCM_BYTEVEC =
sig
  (* Byte order for multi-byte bytevector access. *)
  datatype endian = EndianBig | EndianLittle

  (* Result of a bytevector operation: either a value or an error message. *)
  datatype 'a bv_res =
      BvOk of 'a
    | BvErr of string

  (* `nativeEndianness ()` returns the host platform byte order. *)
  val nativeEndianness : unit -> endian

  (* `makeBytevector (len, fillByte)` allocates a mutable bytevector of `len` bytes. *)
  val makeBytevector : int * int -> ScmVal.scm_val bv_res

  (* `length bv` returns the byte length of `bv`. *)
  val length : ScmVal.scm_val -> int bv_res

  (* `equal (a, b)` tests whether bytevectors `a` and `b` have equal contents. *)
  val equal : ScmVal.scm_val * ScmVal.scm_val -> bool bv_res

  (* `fill (bv, start, count, b)` fills a slice of `bv` with octet `b`. *)
  val fill : ScmVal.scm_val * int * int * int -> unit bv_res

  (* `copy (bv, start, count)` returns a fresh copy of `bv` from `start` for `count` bytes. *)
  val copy : ScmVal.scm_val * int * int -> ScmVal.scm_val bv_res

  (* `copyRange (src, sStart, dst, dStart, count)` copies `count` bytes between bytevectors. *)
  val copyRange : ScmVal.scm_val * int * ScmVal.scm_val * int * int -> unit bv_res

  (* `u8Ref (bv, k)` reads an unsigned 8-bit integer at index `k`. *)
  val u8Ref : ScmVal.scm_val * int -> int bv_res

  (* `s8Ref (bv, k)` reads a signed 8-bit integer at index `k`. *)
  val s8Ref : ScmVal.scm_val * int -> int bv_res

  (* `u8Set (bv, k, v)` writes unsigned octet `v` at index `k`. *)
  val u8Set : ScmVal.scm_val * int * int -> unit bv_res

  (* `s8Set (bv, k, v)` writes signed 8-bit integer `v` at index `k`. *)
  val s8Set : ScmVal.scm_val * int * int -> unit bv_res

  (* `u16Ref (bv, k, en)` reads an unsigned 16-bit integer using endianness `en`. *)
  val u16Ref : ScmVal.scm_val * int * endian -> int bv_res

  (* `s16Ref (bv, k, en)` reads a signed 16-bit integer using endianness `en`. *)
  val s16Ref : ScmVal.scm_val * int * endian -> int bv_res

  (* `u16Set (bv, k, v, en)` writes an unsigned 16-bit integer using endianness `en`. *)
  val u16Set : ScmVal.scm_val * int * int * endian -> unit bv_res

  (* `s16Set (bv, k, v, en)` writes a signed 16-bit integer using endianness `en`. *)
  val s16Set : ScmVal.scm_val * int * int * endian -> unit bv_res

  (* `u32Ref (bv, k, en)` reads an unsigned 32-bit integer using endianness `en`. *)
  val u32Ref : ScmVal.scm_val * int * endian -> IntInf.int bv_res

  (* `s32Ref (bv, k, en)` reads a signed 32-bit integer using endianness `en`. *)
  val s32Ref : ScmVal.scm_val * int * endian -> IntInf.int bv_res

  (* `u32Set (bv, k, v, en)` writes an unsigned 32-bit integer using endianness `en`. *)
  val u32Set : ScmVal.scm_val * int * IntInf.int * endian -> unit bv_res

  (* `s32Set (bv, k, v, en)` writes a signed 32-bit integer using endianness `en`. *)
  val s32Set : ScmVal.scm_val * int * IntInf.int * endian -> unit bv_res

  (* `u64Ref (bv, k, en)` reads an unsigned 64-bit integer using endianness `en`. *)
  val u64Ref : ScmVal.scm_val * int * endian -> IntInf.int bv_res

  (* `s64Ref (bv, k, en)` reads a signed 64-bit integer using endianness `en`. *)
  val s64Ref : ScmVal.scm_val * int * endian -> IntInf.int bv_res

  (* `u64Set (bv, k, v, en)` writes an unsigned 64-bit integer using endianness `en`. *)
  val u64Set : ScmVal.scm_val * int * IntInf.int * endian -> unit bv_res

  (* `s64Set (bv, k, v, en)` writes a signed 64-bit integer using endianness `en`. *)
  val s64Set : ScmVal.scm_val * int * IntInf.int * endian -> unit bv_res

  (* `uintRef (bv, k, en, size)` reads an unsigned `size`-byte integer. *)
  val uintRef : ScmVal.scm_val * int * endian * int -> IntInf.int bv_res

  (* `sintRef (bv, k, en, size)` reads a signed `size`-byte integer. *)
  val sintRef : ScmVal.scm_val * int * endian * int -> IntInf.int bv_res

  (* `uintSet (bv, k, v, en, size)` writes an unsigned `size`-byte integer. *)
  val uintSet : ScmVal.scm_val * int * IntInf.int * endian * int -> unit bv_res

  (* `sintSet (bv, k, v, en, size)` writes a signed `size`-byte integer. *)
  val sintSet : ScmVal.scm_val * int * IntInf.int * endian * int -> unit bv_res

  (* `ieeeSingleRef (bv, k, en)` reads an IEEE-754 single-precision float. *)
  val ieeeSingleRef : ScmVal.scm_val * int * endian -> real bv_res

  (* `ieeeSingleSet (bv, k, r, en)` writes an IEEE-754 single-precision float. *)
  val ieeeSingleSet : ScmVal.scm_val * int * real * endian -> unit bv_res

  (* `ieeeDoubleRef (bv, k, en)` reads an IEEE-754 double-precision float. *)
  val ieeeDoubleRef : ScmVal.scm_val * int * endian -> real bv_res

  (* `ieeeDoubleSet (bv, k, r, en)` writes an IEEE-754 double-precision float. *)
  val ieeeDoubleSet : ScmVal.scm_val * int * real * endian -> unit bv_res

  (* `stringToUtf8 arr` encodes Unicode scalar array `arr` as a UTF-8 bytevector. *)
  val stringToUtf8 : int array -> ScmVal.scm_val

  (* `utf8ToString (bv, start, count)` decodes a slice of `bv` from UTF-8. *)
  val utf8ToString : ScmVal.scm_val * int * int -> ScmVal.scm_val bv_res

  (* `stringToUtf16 (arr, en)` encodes Unicode scalar array `arr` as UTF-16. *)
  val stringToUtf16 : int array * endian -> ScmVal.scm_val

  (* `utf16ToString (bv, enOpt, forceEn)` decodes UTF-16 bytes with optional BOM handling. *)
  val utf16ToString : ScmVal.scm_val * endian option * bool -> ScmVal.scm_val bv_res

  (* `stringToUtf32 (arr, en)` encodes Unicode scalar array `arr` as UTF-32. *)
  val stringToUtf32 : int array * endian -> ScmVal.scm_val

  (* `utf32ToString (bv, enOpt, forceEn)` decodes UTF-32 bytes with optional BOM handling. *)
  val utf32ToString : ScmVal.scm_val * endian option * bool -> ScmVal.scm_val bv_res

  (* `bytevectorToUintList (bv, en, size)` splits `bv` into a list of unsigned integers. *)
  val bytevectorToUintList : ScmVal.scm_val * endian * int -> ScmVal.scm_val bv_res

  (* `bytevectorToSintList (bv, en, size)` splits `bv` into a list of signed integers. *)
  val bytevectorToSintList : ScmVal.scm_val * endian * int -> ScmVal.scm_val bv_res

  (* `uintListToBytevector (xs, en, size)` packs unsigned integers `xs` into a bytevector. *)
  val uintListToBytevector : IntInf.int list * endian * int -> ScmVal.scm_val bv_res

  (* `sintListToBytevector (xs, en, size)` packs signed integers `xs` into a bytevector. *)
  val sintListToBytevector : IntInf.int list * endian * int -> ScmVal.scm_val bv_res
end

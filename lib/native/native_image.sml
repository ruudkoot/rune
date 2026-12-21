(* An image of native code (NATIVE_IMAGE): written by the back end beside
   the program, read by runtime/register/jit/aot.c, whose layout this one
   follows word for word. *)
structure NativeImage :> NATIVE_IMAGE =
struct
  type landing = {offset : int, pc : int, mask : IntInf.int}
  type func = {id : int, start : int, size : int, regEntry : int, frame : int, need : int, landings : landing list}
  type image = {layoutKey : int, programHash : int, programSize : int, nprog : int, funcs : func list,
                code : Word8Vector.vector, helpers : (int * string) list, reals : (int * int) list, flags : int}

  val version = 2
  val headerSize = 44

  fun hash (v : Word8Vector.vector) : int =
    let
      val h = Word8Vector.foldl (fn (b, h) => Word32.* (Word32.xorb (h, Word32.fromInt (Word8.toInt b)), 0wx01000193))
                                0wx811C9DC5 v
    in Word32.toInt (Word32.andb (h, 0wx3FFFFFFF)) end

  fun u32 (b, n) = ByteBuf.pushU32LE (b, Word32.fromInt n)

  fun encode ({layoutKey, programHash, programSize, nprog, funcs, code, helpers, reals, flags} : image) =
    let
      val b = ByteBuf.new (headerSize + Word8Vector.length code + 64 * List.length funcs + 256)
    in
      ByteBuf.pushString (b, "RNAT");
      List.app (fn n => u32 (b, n))
               [version, layoutKey, programHash, programSize, nprog, List.length funcs, Word8Vector.length code,
                List.length helpers, List.length reals, flags];
      List.app (fn (off, name) => (u32 (b, off); u32 (b, String.size name); ByteBuf.pushString (b, name))) helpers;
      List.app (fn (off, ix) => (u32 (b, off); u32 (b, ix))) reals;
      List.app (fn {id, start, size, regEntry, frame, need, landings} =>
                  (List.app (fn n => u32 (b, n)) [id, start, size, regEntry, frame, need, List.length landings];
                   List.app (fn {offset, pc, mask} => (u32 (b, offset); u32 (b, pc); ByteBuf.pushU64LE (b, mask)))
                            landings))
               funcs;
      ByteBuf.pushBytes (b, code);
      ByteBuf.toVector b
    end

  fun decode (v : Word8Vector.vector) : image =
    let
      val len = Word8Vector.length v
      fun need (at, n) = if at + n > len then raise Fail "native image: cut short" else ()
      (* every word of an image is below 2^30, which a 31-bit int holds *)
      fun w at =
        let val () = need (at, 4) val x = Binary.getU32LE (v, at)
        in if Word32.>= (x, 0wx40000000) then raise Fail "native image: a word past 2^30" else Word32.toInt x end
      fun str (at, n) = (need (at, n); CharVector.tabulate (n, fn i => Char.chr (Word8.toInt (Word8Vector.sub (v, at + i)))))
      val () = if len < headerSize orelse str (0, 4) <> "RNAT" orelse w 4 <> version
               then raise Fail "native image: not an image of this version" else ()
      val nfuncs = w 24 and ncode = w 28 and nhelp = w 32 and nreal = w 36
      fun list (0, at, _) = ([], at)
        | list (k, at, one) =
            let val (x, at') = one at
                val (xs, at'') = list (k - 1, at', one)
            in (x :: xs, at'') end
      val (helpers, at) = list (nhelp, headerSize, fn at => let val n = w (at + 4) in ((w at, str (at + 8, n)), at + 8 + n) end)
      val (reals, at) = list (nreal, at, fn at => ((w at, w (at + 4)), at + 8))
      val (funcs, at) =
        list (nfuncs, at, fn at =>
          let
            val (landings, at') =
              list (w (at + 24), at + 28, fn a => (need (a, 16); ({offset = w a, pc = w (a + 4), mask = Binary.getU64LE (v, a + 8)}, a + 16)))
          in
            ({id = w at, start = w (at + 4), size = w (at + 8), regEntry = w (at + 12), frame = w (at + 16),
              need = w (at + 20), landings = landings}, at')
          end)
      val () = if len - at <> ncode then raise Fail "native image: its sizes do not add up" else ()
    in
      {layoutKey = w 8, programHash = w 12, programSize = w 16, nprog = w 20, funcs = funcs,
       code = Word8VectorSlice.vector (Word8VectorSlice.slice (v, at, NONE)), helpers = helpers, reals = reals,
       flags = w 40}
    end
end

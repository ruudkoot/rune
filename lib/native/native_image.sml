(* An image of native code (NATIVE_IMAGE): written by the back end beside
   the program, read by runtime/register/jit/aot.c, whose layout this one
   follows word for word. *)
structure NativeImage :> NATIVE_IMAGE =
struct
  type landing = {offset : int, pc : int, mask : IntInf.int}
  type sync = {pc : int, mask : IntInf.int}
  type func = {id : int, start : int, size : int, regEntry : int, frame : int, need : int, landings : landing list, syncs : sync list}
  type image = {layoutKey : int, programHash : int, programSize : int, nprog : int, funcs : func list,
                code : Word8Vector.vector, helpers : (int * string) list, reals : (int * int) list, flags : int}

  val version = 3
  val headerSize = 44

  fun hash (v : Word8Vector.vector) : int =
    let
      val h = Word8Vector.foldl (fn (b, h) => Word32.* (Word32.xorb (h, Word32.fromInt (Word8.toInt b)), 0wx01000193))
                                0wx811C9DC5 v
    in Word32.toInt (Word32.andb (h, 0wx3FFFFFFF)) end

  fun u32 (b, n) = ByteBuf.pushU32LE (b, Word32.fromInt n)

  (* The slots past the 64th. The masks of a frame of more have so many
     words past the first; most of a function's say the same there, so it
     has the ones that differ, its sets, and each landing and sync the
     number of its own. *)
  fun wordsPast frame = if frame > 64 then (frame - 1) div 64 else 0
  val two64 = IntInf.pow (2, 64)
  fun past (mask : IntInf.int) = IntInf.~>> (mask, 0w64)
  (* a set is written as its words that are not 0, each with its number
     from 0: the top level may have a thousand slots, and few of them live *)
  fun wordsOf (set : IntInf.int) =
    let fun go (_, 0, acc) = List.rev acc
          | go (k, m, acc) = let val w = IntInf.mod (m, two64) in go (k + 1, past m, if w = 0 then acc else (k, w) :: acc) end
    in go (0, set, []) end
  (* the sets of the masks, and each one's number among them *)
  fun numbered (masks : IntInf.int list) =
    let
      val size = 1021
      val table = Array.array (size, [] : (IntInf.int * int) list)
      fun one (mask, (sets, n, numbers)) =
        let val set = past mask val h = IntInf.toInt (IntInf.mod (set, IntInf.fromInt size))
        in
          case List.find (fn (s, _) => s = set) (Array.sub (table, h)) of
            SOME (_, k) => (sets, n, k :: numbers)
          | NONE => (Array.update (table, h, (set, n) :: Array.sub (table, h)); (set :: sets, n + 1, n :: numbers))
        end
      val (sets, _, numbers) = List.foldl one ([], 0, []) masks
    in (List.rev sets, List.rev numbers) end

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
      List.app (fn {id, start, size, regEntry, frame, need, landings, syncs} =>
                  let val words = wordsPast frame
                  in
                    List.app (fn n => u32 (b, n)) [id, start, size, regEntry, frame, need, List.length landings];
                    List.app (fn {offset, pc, mask} =>
                                (u32 (b, offset); u32 (b, pc); ByteBuf.pushU64LE (b, if words = 0 then mask else IntInf.mod (mask, two64))))
                             landings;
                    if words = 0 then ()
                    else
                      let val (sets, numbers) = numbered (List.map #mask landings @ List.map #mask syncs)
                      in
                        u32 (b, List.length syncs); u32 (b, List.length sets);
                        List.app (fn set => let val ws = wordsOf set
                                            in u32 (b, List.length ws); List.app (fn (k, w) => (u32 (b, k); ByteBuf.pushU64LE (b, w))) ws end) sets;
                        List.app (fn k => u32 (b, k)) (List.take (numbers, List.length landings));
                        ListPair.app (fn ({pc, ...} : sync, k) => (u32 (b, pc); u32 (b, k))) (syncs, List.drop (numbers, List.length landings))
                      end
                  end)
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
            val words = wordsPast (w (at + 16))
            val (landings, at') =
              list (w (at + 24), at + 28, fn a => (need (a, 16); ({offset = w a, pc = w (a + 4), mask = Binary.getU64LE (v, a + 8)}, a + 16)))
            (* the set at a, a mask *)
            fun set a =
              let val (ws, a) = list (w a, a + 4, fn a => (need (a, 12); ((w a, Binary.getU64LE (v, a + 4)), a + 12)))
              in (List.foldl (fn ((k, x), m) => IntInf.orb (m, IntInf.<< (x, Word.fromInt (64 * (k + 1))))) 0 ws, a) end
            val (landings, syncs, at') =
              if words = 0 then (landings, [], at')
              else
                let
                  val (sets, a) = list (w (at' + 4), at' + 8, set)
                  val sets = Vector.fromList sets
                  fun numbered a = Vector.sub (sets, w a) handle Subscript => raise Fail "native image: no such set"
                  val (past, a) = list (List.length landings, a, fn a => (numbered a, a + 4))
                  val (syncs, a) = list (w at', a, fn a => ({pc = w a, mask = numbered (a + 4)}, a + 8))
                in
                  (ListPair.map (fn ({offset, pc, mask}, p) => {offset = offset, pc = pc, mask = IntInf.orb (mask, p)}) (landings, past), syncs, a)
                end
          in
            ({id = w at, start = w (at + 4), size = w (at + 8), regEntry = w (at + 12), frame = w (at + 16),
              need = w (at + 20), landings = landings, syncs = syncs}, at')
          end)
      val () = if len - at <> ncode then raise Fail "native image: its sizes do not add up" else ()
    in
      {layoutKey = w 8, programHash = w 12, programSize = w 16, nprog = w 20, funcs = funcs,
       code = Word8VectorSlice.vector (Word8VectorSlice.slice (v, at, NONE)), helpers = helpers, reals = reals,
       flags = w 40}
    end
end

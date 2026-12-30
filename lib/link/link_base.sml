(* What the two linkers have in common (ELF_LINK, PE_LINK): their inputs,
   the members an archive gives, growable vectors and little-endian fields.
   Offsets in a file are ints, it being one array; addresses, values and
   addends are IntInf.int where they may not fit a 31-bit int (R41).
   Neither the structure nor its exception leaves the library: a linker
   makes its own `Error` of `Refused`. *)
structure LinkBase =
struct
  exception Refused of string
  fun err s = raise Refused s

  val zero = IntInf.fromInt 0
  fun I n = IntInf.fromInt n

  fun alignUp (n, a) =
    if a <= 1 then n
    else
      let val r = n mod a
      in if r = 0 then n else n + (a - r) end
  fun isPow2 n = n > 0 andalso Word32.andb (Word32.fromInt n, Word32.fromInt (n - 1)) = 0w0
  (* a size, an alignment or an offset of an input, which must fit an int *)
  fun toInt (what, n) =
    if IntInf.>= (n, zero) andalso IntInf.< (n, I 1073741824) then IntInf.toInt n
    else err (what ^ " out of range: " ^ IntInf.toString n)

  (* What is read of an input: a file, no more than lib/binfmt reads of any;
     an object that the caller has just made (`made`), which there is no
     guard to keep against, as much as an offset in it reaches (toInt). Its
     symbols and relocations all, whatever their number: a table cut short
     would make a wrong executable. *)
  fun limits (name, bytes, made) : BinfmtLimits.limits =
    let
      val {mode, maxFileBytes, maxSections, maxSegments, maxArchiveMembers, maxDecompressedBytes, maxDwarfDepth, ...} = BinfmtLimits.defaults
      val most = if made then 1073741823 else maxFileBytes
      val size = Word8Vector.length bytes
    in
      if size > most then
        err (name ^ ": " ^ Int.toString size ^ " bytes, more than the " ^ Int.toString most ^ " that the linker takes of "
             ^ (if made then "one object" else "a file"))
      else
        {mode = mode, maxFileBytes = most, maxSections = maxSections, maxSegments = maxSegments, maxSymbols = most, maxRelocations = most,
         maxArchiveMembers = maxArchiveMembers, maxDecompressedBytes = maxDecompressedBytes, maxDwarfDepth = maxDwarfDepth}
    end

  (* an executable's end in memory, which every 32-bit distance within it
     and every address from its base is to reach *)
  val tooLarge = "the executable would take 2 GiB in memory or more, which its distances of 32 bits do not reach"
  fun reaches size = if IntInf.>= (I size, IntInf.pow (I 2, 31)) then err tooLarge else ()

  (* ---- a growable vector ---- *)
  fun dyn () = (ref (Array.fromList []), ref 0)
  fun dynPush ((arr, n), x) =
    (if !n >= Array.length (!arr) then
       let val a = Array.array (Int.max (8, 2 * !n), x)
       in Array.copy {src = !arr, dst = a, di = 0}; arr := a end
     else ();
     Array.update (!arr, !n, x); n := !n + 1; !n - 1)
  fun dynSub ((arr, _), i) = Array.sub (!arr, i)
  fun dynUpdate ((arr, _), i, x) = Array.update (!arr, i, x)
  fun dynLen (_, n) = !n
  fun dynApp f d = let fun go i = if i < dynLen d then (f (i, dynSub (d, i)); go (i + 1)) else () in go 0 end

  (* ---- numbers into bytes, little-endian ---- *)
  fun putInt (a, off, n : int, count) =
    let fun go (i, n) = if i < count then (Word8Array.update (a, off + i, Word8.fromInt n); go (i + 1, n div 256))
                        else ()
    in go (0, n) end
  fun put (a, off, n : IntInf.int, count) =
    if IntInf.>= (n, I ~1073741824) andalso IntInf.< (n, I 1073741824) then putInt (a, off, IntInf.toInt n, count)
    else
      let
        fun go (i, n) =
          if i < count then
            (Word8Array.update (a, off + i, Word8.fromInt (IntInf.toInt (IntInf.mod (n, I 256))));
             go (i + 1, IntInf.div (n, I 256)))
          else ()
      in go (0, n) end
  fun putVec (a, off, v) = Word8Array.copyVec {src = v, dst = a, di = off}

  (* ---- archives ---- *)
  type archive = {path : string, members : BinfmtAr.member vector, index : (string * int) list, loaded : bool array}

  fun archive (path, v) : archive =
    let
      val a = BinfmtAr.parse (limits (path, v, false)) v handle BinfmtError.Error d => err (path ^ ": " ^ BinfmtError.toString d)
      val members = Vector.fromList (#members a)
    in
      {path = path, members = members,
       index = List.map (fn {symbolName, memberIndex} => (symbolName, memberIndex)) (#symbols a),
       loaded = Array.array (Vector.length members, false)}
    end

  (* `pull (archives, wanted, add)` adds a member for each symbol that is
     wanted and that an archive's index has, archive by archive, until none
     is added: a member may want others. A symbol that several archives have
     is taken from the first of them, whichever of them is searched when it
     comes to be wanted. It returns how many members there were. *)
  fun pull (archives : archive list, wanted : string -> bool, add : string * Word8Vector.vector -> unit) : int =
    let
      (* each symbol of the archives before the last, with every earlier
         archive that has it and whether that member of its is loaded *)
      val earlier : (int * (unit -> bool)) list StringTable.table = StringTable.new 1024
      val narch = List.length archives
      fun note (k, {index, loaded, ...} : archive) =
        List.app (fn (name, mi) =>
                    let
                      val entry = (k, fn () => mi >= 0 andalso mi < Array.length loaded andalso Array.sub (loaded, mi))
                    in
                      case StringTable.find (earlier, name) of
                        SOME xs => StringTable.insert (earlier, name, entry :: xs)
                      | NONE => StringTable.insert (earlier, name, [entry])
                    end)
                 index
      val placed = ListPair.zip (List.tabulate (narch, fn k => k), archives)
      val () = List.app (fn (k, a) => if k + 1 < narch then note (k, a) else ()) placed
      (* one was left for an archive before it, which the next round searches *)
      val left = ref false
      fun another (k, name) =
        case StringTable.find (earlier, name) of
          SOME xs =>
            if List.exists (fn (j, isLoaded) => j < k andalso not (isLoaded ())) xs then (left := true; true)
            else false
        | NONE => false
      fun round () =
        List.foldl
          (fn ((k, {path, members, index, loaded}), n) =>
             List.foldl
               (fn ((name, mi), n) =>
                  if mi >= 0 andalso mi < Array.length loaded andalso Array.sub (loaded, mi) then n
                  else if not (wanted name) orelse (k > 0 andalso another (k, name)) then n
                  else if mi < 0 orelse mi >= Vector.length members then err (path ^ ": bad index")
                  else
                    let val m = Vector.sub (members, mi)
                    in Array.update (loaded, mi, true); add (path ^ "(" ^ #name m ^ ")", #data m); n + 1 end)
               n index)
          0 placed
      fun rounds n = (left := false;
                      case round () of 0 => if !left then rounds n else n | k => rounds (n + k))
    in rounds 0 end
end

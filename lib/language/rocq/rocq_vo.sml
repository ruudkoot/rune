(* A .vo from its bytes: the header, the segments (`RocqSegments`), their values
   (`OCamlMarshal`, `RocqShapes`) and what these say (`RocqReader`).

   Implements: ROCQ_VO *)
structure RocqVo :> ROCQ_VO =
struct
  fun recognise start = String.isPrefix "Coq!" start

  fun version start =
    if recognise start andalso String.size start >= 8 then
      let
        fun byte i = Word32.fromInt (Char.ord (String.sub (start, 4 + i)))
        val word = List.foldl (fn (i, w) => Word32.orb (Word32.<< (w, 0w8), byte i)) 0w0 [0, 1, 2, 3]
      in
        SOME (Word32.toInt word) handle Overflow => NONE
      end
    else NONE

  fun release v =
    String.concatWith "." (map Int.toString [v div 10000, v div 100 mod 100, v mod 100])

  type tables = RocqReader.tables

  fun tables shared : tables = {terms = TermStore.new shared, names = RocqNames.new ()}

  (* `proofs` is the table of them, `reader` what makes their terms, and `first`
     how many terms of each kind the library segment had. *)
  type file =
    {library : RocqDecl.library, requires : (Names.name * string) list, digest : string,
     proofs : OCamlMarshal.value, reader : RocqReader.reader, first : int vector, name : string, objects : int,
     skipped : int}

  (* `f ()`, whose faults are the file's. *)
  fun about name f =
    f ()
    handle Verdict.Stop (v, why) => raise Verdict.Stop (v, name ^ ": " ^ why)
         | TermStore.Full => raise Verdict.Stop (Verdict.OutOfResources, name ^ ": the store of terms is full")
         | Overflow =>
             raise Verdict.Stop (Verdict.OutOfResources,
                                 name ^ ": a number in it is larger than an int of this machine")
         | Size => raise Verdict.Stop (Verdict.OutOfResources, name ^ ": it is too large for this machine")

  fun checkVersion text =
    let
      fun named v = "Rocq " ^ release v ^ " (" ^ Int.toString v ^ ")"
      val ours = named Pins.rocqVo ^ " alone"
    in
      if not (recognise text) then Verdict.reject "it is no .vo of Rocq"
      else
        case version text of
          NONE => Verdict.decline ("it does not say which version of Rocq wrote it, and this reads those of " ^ ours)
        | SOME v =>
            if v = Pins.rocqVo then ()
            else Verdict.decline ("it was written by " ^ named v ^ ", and this reads those of " ^ ours)
    end

  (* What the kernel had required is what was asked for, but for what another of
     them requires. *)
  fun checkRequired (kernel, asked) =
    let
      val digests : string IntTable.table = IntTable.new 16
    in
      app (fn (n, d) => IntTable.insert (digests, Names.number n, d)) asked;
      app (fn (n, d) =>
             if IntTable.find (digests, Names.number n) = SOME d then ()
             else Verdict.reject "its summary requires other libraries than its declarations")
          kernel
    end

  (* The value in a segment, which is of one of the shapes, and what makes
     something of its memory. *)
  fun segment (tables, text, segments, name, shape) =
    let
      val {start, length, digest, ...} = RocqSegments.find (segments, name)
      val bytes = String.substring (text, start, length)
      val () = RocqSegments.verify (name, bytes, digest)
      fun bad (p, why) =
        Verdict.reject ("in its segment " ^ name ^ ", at byte " ^ Int.toString p ^ ", " ^ why)
      val {memory, value, stop, objects, skipped} =
        OCamlMarshal.read (RocqShapes.shapes, shape) {text = bytes, start = 0}
        handle OCamlMarshal.Malformed at => bad at
    in
      if stop = length then () else bad (stop, "bytes after the value");
      {value = value, reader = RocqReader.reader (tables, memory, length), digest = digest,
       objects = objects, skipped = skipped}
    end

  fun ofSummary (tables, text, segments) =
    let
      val {value, reader, objects, skipped, ...} = segment (tables, text, segments, "summary", "summary")
    in
      (#summary reader value, objects, skipped)
    end

  fun summary (tables, {name, text}) =
    about name (fn () =>
      (checkVersion text; #1 (ofSummary (tables, text, RocqSegments.segments text))))

  fun read (tables, {name, text}) : file =
    about name (fn () =>
      let
        val () = checkVersion text
        val segments = RocqSegments.segments text
        fun get (name, shape) = segment (tables, text, segments, name, shape)

        (* a segment's memory is let go when what it declares is made *)
        fun ofLibrary () =
          let val {value, reader, digest, objects, skipped} = get ("library", "library")
          in (#library reader value, Array.vector (#terms reader), digest, objects, skipped)
          end
        fun ofCode () =
          let val {objects, skipped, ...} = get ("vmlibrary", "machine library") in (objects, skipped) end

        val ({name = summaryName, requires}, n1, k1) = ofSummary (tables, text, segments)
        val (library, first, digest, n2, k2) = ofLibrary ()
        val (n3, k3) = ofCode ()
        val {value = proofs, reader, objects = n4, skipped = k4, ...} = get ("opaques", "proofs")
      in
        if #name library = summaryName then ()
        else Verdict.reject "its summary is of another library than its declarations";
        checkRequired (#requires library, requires);
        {library = library, requires = requires, digest = digest, proofs = proofs, reader = reader,
         first = first, name = name, objects = n1 + n2 + n3 + n4, skipped = k1 + k2 + k3 + k4}
      end)

  fun library (f : file) = #library f
  fun requires (f : file) = #requires f
  fun digest (f : file) = #digest f
  fun proofs ({proofs, reader, ...} : file) = #proofs reader proofs

  fun proof (f as {proofs = all, reader, name, ...} : file, i) =
    if i < 0 orelse i >= proofs f then raise Subscript
    else about (name ^ ", proof " ^ Int.toString i) (fn () => #proof reader (all, i))

  fun forget ({reader, ...} : file) = #forget reader ()

  val constructors =
    ["Rel", "Var", "Meta", "Evar", "Sort", "Cast", "Prod", "Lambda", "LetIn", "App", "Const", "Ind",
     "Construct", "Case", "Fix", "CoFix", "Proj", "Int", "Float", "String", "Array"]

  fun counts ({reader, first, objects, skipped, ...} : file) =
    {terms =
       List.tabulate (length constructors, fn i =>
         (List.nth (constructors, i), Vector.sub (first, i) + Array.sub (#terms reader, i))),
     objects = objects, skipped = skipped}
end

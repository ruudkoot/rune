(* The reader: one pass over the bytes, which fills an array of ints and holds
   each value to its shape as it goes. The format is that of OCaml's
   runtime/extern.c and runtime/intern.c.

   Implements: OCAML_MARSHAL *)
structure OCamlMarshal :> OCAML_MARSHAL =
struct
  datatype shape =
      Int
    | String
    | Float
    | FloatArray
    | Int32
    | Int64
    | NativeInt
    | Enum of int
    | Tuple of shape list
    | Sum of int * shape list list
    | Array of shape
    | List of shape
    | Option of shape
    | Named of string
    | Any
    | Skipped
    | Never of string

  exception Malformed of int * string

  (* ---- Shapes made ready ----

     A shape is `rowLength` times its number, the place of its row in `rows`:
     what to do about a value whose first byte is the one that is added. 0 is
     to look closer, which every byte that is not met often says, and every
     one that is wrong. For the others it is

     * for a small block, where in `fields` the shape of its first field is;
       for one of an array, `~1 -` where the shape of its elements is;
     * for a small integer, a small string and a reference of one, two or four
       bytes, 1.

     `forms` has the same by the numbers of the shapes, for the closer look. *)

  datatype form =
      ASum of int * (int * int) vector
        (* how many constructors have no arguments; of each other, how many
           fields and where in `fields` their shapes begin *)
    | AnArray of int  (* where in `fields` the shape of the elements is *)
    | Anything of int  (* the same for the fields, which is this shape *)
    | AnInt
    | AString
    | AFloat
    | Floats
    | Boxed of char  (* OCaml's letter for it *)
    | Nothing of string
    | ReadOver

  type shapes =
    {rows : int array, fields : int array, forms : form vector,
     names : (string * {shape : int, at : int}) list}

  val rowLength = 256

  fun isBlock b = b >= 0x80
  fun isReference b = b = 4 orelse b = 5 orelse b = 6

  (* What the row of `form` has for the byte `b`. *)
  fun action (form, b) =
    let
      val tag = b mod 16
      val size = b div 16 - 8
      fun when c = if c then 1 else 0
    in
      if isReference b then when (case form of ReadOver => false | Nothing _ => false | _ => true)
      else
        case form of
          ASum (constants, blocks) =>
            if isBlock b then
              if tag < Vector.length blocks andalso #1 (Vector.sub (blocks, tag)) = size
              then #2 (Vector.sub (blocks, tag))
              else 0
            else when (b >= 0x40 andalso b - 0x40 < constants)
        | AnArray at => if isBlock b andalso tag = 0 andalso size > 0 then ~1 - at else 0
        | Anything at =>
            if isBlock b then if size > 0 then ~1 - at else 0 else when (b >= 0x20)
        | AnInt => when (b >= 0x40 andalso not (isBlock b))
        | AString => when (b >= 0x20 andalso b < 0x40)
        | _ => 0
    end

  fun shapes defs : shapes =
    let
      (* Where 0 would be, which says something else in a row, is no field. *)
      val fields = DynArray.new (1024, 0)
      val () = DynArray.push (fields, 0)
      val forms = DynArray.new (256, ReadOver)

      (* The shapes that have a number, those of the names among them. *)
      val made : (shape * int) list ref = ref []

      fun wrong (x, what) = raise Fail ("OCamlMarshal.shapes: " ^ x ^ " is " ^ what)

      fun define x =
        case List.filter (fn (y, _) => y = x) defs of
          [(_, s)] => s
        | [] => wrong (x, "not defined")
        | _ => wrong (x, "defined twice")

      (* The number of `s`, which `xs` name. It is known before what is below it
         is made, so that a shape can be in itself. *)
      fun number (s, xs) =
        case List.find (fn (t, _) => t = s) (!made) of
          SOME (_, i) => (app (fn x => made := (Named x, i) :: !made) xs; i)
        | NONE =>
            case s of
              Named x =>
                if List.exists (fn y => y = x) xs then wrong (x, "defined as itself")
                else number (define x, x :: xs)
            | _ =>
                let val i = DynArray.length forms
                in
                  DynArray.push (forms, ReadOver);
                  made := (s, i) :: map (fn x => (Named x, i)) xs @ !made;
                  DynArray.update (forms, i, form (s, i));
                  i
                end

      and form (s, i) =
        case s of
          Int => AnInt
        | String => AString
        | Float => AFloat
        | FloatArray => Floats
        | Int32 => Boxed #"i"
        | Int64 => Boxed #"j"
        | NativeInt => Boxed #"n"
        | Skipped => ReadOver
        | Never why => Nothing why
        | Any => Anything (add [i])
        | Array t => AnArray (sequence [t])
        | Enum n => ASum (n, Vector.fromList [])
        | Tuple ts => ASum (0, Vector.fromList [(length ts, sequence ts)])
        | Sum (n, cs) => ASum (n, Vector.fromList (map (fn ts => (length ts, sequence ts)) cs))
        | List t => ASum (1, Vector.fromList [(2, sequence [t, s])])
        | Option t => ASum (1, Vector.fromList [(1, sequence [t])])
        | Named _ => Nothing "a name"  (* `number` has none left *)

      (* Where in `fields` these shapes are. *)
      and sequence ts = add (map (fn t => number (t, [])) ts)

      and add numbers =
        let val at = DynArray.length fields
        in app (fn i => DynArray.push (fields, rowLength * i)) numbers; at
        end

      val names =
        map (fn (x, _) => let val i = number (Named x, []) in (x, {shape = rowLength * i, at = add [i]}) end) defs
      val forms = DynArray.toVector forms
    in
      {rows = Array.tabulate (rowLength * Vector.length forms,
                fn i => action (Vector.sub (forms, i div rowLength), i mod rowLength)),
       fields = Array.tabulate (DynArray.length fields, fn i => DynArray.sub (fields, i)),
       forms = forms, names = names}
    end

  (* ---- Memory ----

     An object is the index in `cells` of the second of these:

       note, 256 * size + tag, ...

     A block's fields follow. What is no block has the size 0 here, and then the
     place in `text` where it is: that of the first byte of a string or a float
     array, after which its length has a cell, and that of the code that begins
     a float, a boxed integer or an integer too large for what follows. A float
     array has one cell more, 1 if the highest byte of each element comes first.

     The note is 0 until all of the object is read, and then its shape with 1
     added; or, once a client has put `n` there, `~1 - n`.

     An integer `i` is `i - half`, which is below 0. *)
  type memory = {cells : int array, text : string}
  type value = int

  val half = valOf Int.maxInt div 2 + 1

  (* The first tag of OCaml's that is not one of a constructor, the tags that
     say what a block without fields is, and one of our own in the place of one
     that is never written. *)
  val tagOther = 246
  val tagInt = 251
  val tagString = 252
  val tagFloat = 253
  val tagFloats = 254
  val tagBoxed = 255

  (* Each memory begins with the one empty array, and then the cell that has
     the value. *)
  val empty = 1
  val cellOfValue = 2

  fun isInt v = v < 0
  fun key v : int = v

  fun tag ({cells, ...} : memory, v) = Array.sub (cells, v) mod 256

  fun size ({cells, ...} : memory, v) =
    let val header = Array.sub (cells, v)
    in if header mod 256 >= tagOther then Array.sub (cells, v + 2) else header div 256
    end

  fun field ({cells, ...} : memory, v, i) =
    if 0 <= i andalso i < Array.sub (cells, v) div 256 then Array.sub (cells, v + 1 + i) else raise Subscript

  fun note ({cells, ...} : memory, v) =
    let val n = Array.sub (cells, v - 1) in if n < 0 then ~1 - n else 0 end
  fun setNote ({cells, ...} : memory, v, n) = Array.update (cells, v - 1, ~1 - n)

  fun string ({cells, text} : memory, v) =
    String.substring (text, Array.sub (cells, v + 1), Array.sub (cells, v + 2))

  fun byte (text, i) = Char.ord (String.sub (text, i))

  (* The 8, 4 or fewer bytes from `at` on, the highest first, or last. *)
  fun bits (text, at, k, highFirst) =
    let
      fun go (i, w) =
        if i = k then w
        else
          go (i + 1,
              Word64.orb (Word64.<< (w, 0w8),
                          Word64.fromInt (byte (text, if highFirst then at + i else at + k - 1 - i))))
    in
      go (0, 0w0)
    end

  (* The same with the sign of the highest byte. *)
  fun signed (text, at, k) =
    let val up = Word.fromInt (64 - 8 * k)
    in Word64.~>> (Word64.<< (bits (text, at, k, true), up), up)
    end

  fun word ({cells, text} : memory, v) =
    if v < 0 then Word64.fromInt (v + half)
    else
      let val at = Array.sub (cells, v + 1)
      in
        case byte (text, at) of
          2 => signed (text, at + 1, 4)
        | 3 => signed (text, at + 1, 8)
        | 0xB => bits (text, at + 1, 8, true)
        | 0xC => bits (text, at + 1, 8, false)
        | _ => (* a boxed integer: its code, `_`, a letter, a zero *)
            case String.sub (text, at + 2) of
              #"i" => signed (text, at + 4, 4)
            | #"j" => signed (text, at + 4, 8)
            | _ => signed (text, at + 5, if byte (text, at + 4) = 1 then 4 else 8)
      end

  fun int (m, v) = if v < 0 then v + half else Int.fromLarge (Word64.toLargeIntX (word (m, v)))

  fun element ({cells, text} : memory, v, i) =
    if 0 <= i andalso i < Array.sub (cells, v + 2)
    then bits (text, Array.sub (cells, v + 1) + 8 * i, 8, Array.sub (cells, v + 3) = 1)
    else raise Subscript

  (* ---- Reading ---- *)

  fun wrong (p, why) = raise Malformed (p, why)
  fun short p = wrong (p, "the bytes end too soon")

  (* The number in the `k` bytes at `p`, the highest first, which all have to be
     before `stop`. It counts bytes, objects or fields, or quarters of a field,
     and the text has at least a byte for each of those. *)
  fun count (text, p, k, stop) =
    let
      val most = 4 * String.size text
      fun go (i, n) =
        if i = p + k then n
        else if n > most div 256 then wrong (p, "a length of more than there are bytes")
        else go (i + 1, n * 256 + byte (text, i))
    in
      if k > stop - p then short p else go (p, 0)
    end

  (* The place after the boxed integer whose code is at `p`. *)
  fun afterBoxed (text, p, stop) =
    let
      fun ends n = if n > stop - p then short p else p + n
      fun noInteger () = wrong (p, "a custom block that is no boxed integer")
    in
      ignore (ends 5);
      if String.sub (text, p + 1) <> #"_" orelse byte (text, p + 3) <> 0 then noInteger ()
      else
        case (String.sub (text, p + 2), byte (text, p + 4)) of
          (#"i", _) => ends 8
        | (#"j", _) => ends 12
        | (#"n", 1) => ends 9
        | (#"n", 2) => ends 13
        | _ => noInteger ()
    end

  fun noCode (p, c) =
    wrong (p, if c = 0x10 orelse c = 0x11 then "a function"
              else if c = 0x18 then "a custom block that is no boxed integer"
              else "a byte that begins no value, " ^ Int.toString c)

  (* Reads over `k` values from `p` on, when `n` objects have been read: the
     place after them, and how many have been read then. *)
  fun over (text, stop, p, k, n) =
    if k = 0 then (p, n)
    else if k > stop - p then short p
    else
      let
        val c = byte (text, p)
        fun next (p, n) = over (text, stop, p, k - 1, n)
        fun length (i, j) = count (text, p + i, j, stop)
        fun block (p, size) =
          if size = 0 then next (p, n) else over (text, stop, p, k - 1 + size, n + 1)
        fun bytes (p, size) = if size > stop - p then short p else next (p + size, n + 1)
        fun floats (p, size) = if size > (stop - p) div 8 then short p else next (p + 8 * size, n + 1)
      in
        if c >= 0x80 then block (p + 1, c div 16 - 8)
        else if c >= 0x40 then next (p + 1, n)
        else if c >= 0x20 then bytes (p + 1, c - 0x20)
        else
          case c of
            0 => next (p + 2, n)
          | 1 => next (p + 3, n)
          | 2 => next (p + 5, n)
          | 3 => next (p + 9, n)
          | 4 => next (p + 2, n)
          | 5 => next (p + 3, n)
          | 6 => next (p + 5, n)
          | 0x14 => next (p + 9, n)
          | 8 => block (p + 5, length (1, 3) div 4)
          | 0x13 => block (p + 9, length (1, 7) div 4)
          | 9 => bytes (p + 2, length (1, 1))
          | 0xA => bytes (p + 5, length (1, 4))
          | 0x15 => bytes (p + 9, length (1, 8))
          | 0xB => bytes (p + 1, 8)
          | 0xC => bytes (p + 1, 8)
          | 0xD => floats (p + 2, length (1, 1))
          | 0xE => floats (p + 2, length (1, 1))
          | 0xF => floats (p + 5, length (1, 4))
          | 7 => floats (p + 5, length (1, 4))
          | 0x16 => floats (p + 9, length (1, 8))
          | 0x17 => floats (p + 9, length (1, 8))
          | 0x12 => next (afterBoxed (text, p, stop), n + 1)
          | 0x19 => next (afterBoxed (text, p, stop), n + 1)
          | _ => noCode (p, c)
      end

  (* The blocks that are not whole, the innermost first: each with its shape,
     and of the block that it is a field of the next cell to fill, the end of
     its cells, where in `fields` the shape of that cell is, and how far from
     there the one of the cell after it is, 1 or 0. *)
  datatype blocks =
      Outside
    | Inside of int * int * int * int * int * int * blocks

  (* What there is to read and where it goes. The value ends before `stop`; `at`
     has where the object of each number is, or 0 if it was read over, with room
     for as many as there are bytes; and `skipped` is how many were read over. A
     cell that is not there raises `Subscript`. *)
  type reading =
    {shapes : shapes, text : string, stop : int, at : int array, cells : int array,
     held : int list IntTable.table, skipped : int ref}

  fun formOf ({forms, ...} : shapes, s) = Vector.sub (forms, s div rowLength)

  (* A value of the shape `s` was due at `p`. *)
  fun unexpected (shapes as {names, ...} : shapes, p, s, blocks, found) =
    let
      fun nameOf s = Option.map #1 (List.find (fn (_, {shape, ...}) => shape = s) names)
      fun around (Inside (_, s, _, _, _, _, blocks), n) =
            if n = 0 then ""
            else
              (case nameOf s of
                 SOME x => " in " ^ x ^ around (blocks, n - 1)
               | NONE => around (blocks, n))
        | around (Outside, _) = ""
      fun named other = Option.getOpt (nameOf s, other)
      val (due, what) =
        case formOf (shapes, s) of
          AnInt => ("an integer", "")
        | AString => (named "a string", "")
        | AFloat => ("a float", "")
        | Floats => ("an array of floats", "")
        | Boxed c => ("a boxed integer _" ^ str c, "")
        | Nothing why => ("nothing", ", which would be " ^ why)
        | AnArray _ => (named "an array", "")
        | _ => (named "a constructor", "")
    in
      wrong (p, found ^ what ^ " where " ^ due ^ " is due" ^ around (blocks, 3))
    end

  (* Whether each object of the list, all of it read, is of the shape beside it.
     OCaml may share what is equal whatever its types are, so that an object
     which was held to one shape is met where another is due. It is then walked
     again, once for each shape that it is met with. *)
  fun holds (_, []) = true
    | holds (reading as {shapes, text, cells, held, ...} : reading, (v, s) :: rest) =
        let
          fun others () = holds (reading, rest)
          fun object t = v >= 0 andalso Array.sub (cells, v) mod 256 = t
          (* the fields, whose shapes begin at `r` *)
          fun all (r, stride) =
            let
              val size = Array.sub (cells, v) div 256
              val known = Option.getOpt (IntTable.find (held, v), [])
              fun go (i, todo) =
                if i = size then todo
                else
                  go (i + 1,
                      (Array.sub (cells, v + 1 + i), Array.sub (#fields shapes, r + stride * i)) :: todo)
            in
              if List.exists (fn t => t = s) known then others ()
              else (IntTable.insert (held, v, s :: known); holds (reading, go (0, rest)))
            end
        in
          case formOf (shapes, s) of
            Anything _ => others ()
          | AnInt => (v < 0 orelse object tagInt) andalso others ()
          | AString => object tagString andalso others ()
          | AFloat => object tagFloat andalso others ()
          | Floats => (object tagFloats orelse v = empty) andalso others ()
          | Boxed c =>
              object tagBoxed andalso String.sub (text, Array.sub (cells, v + 1) + 2) = c andalso others ()
          | AnArray r => object 0 andalso all (r, 0)
          | ASum (constants, blocks) =>
              if v < 0 then 0 <= v + half andalso v + half < constants andalso others ()
              else
                let
                  val header = Array.sub (cells, v)
                  val tag = header mod 256
                in
                  tag < Vector.length blocks
                  andalso (let val (size, r) = Vector.sub (blocks, tag)
                           in header div 256 = size andalso all (r, 1)
                           end)
                end
          | _ => false
        end

  (* The most fields of a block, for its header has to be an int. *)
  val mostFields = valOf Int.maxInt div 256 - 1

  (* Whether an integer of four bytes is an int of this machine, and less than
     `half`. *)
  val roomy = case Int.precision of SOME p => p >= 40 | NONE => true

  (* What a closer look at a value found: all of it, with the place after it,
     the end of the cells in use, and how many objects there are now; or a
     block, whose fields begin at a place, with its tag, its size and what a
     row says of such a block. *)
  datatype found = Whole of int * int * int | Block of int * int * int * int

  (* A closer look at the value of the shape `s` that begins at `p`, for the
     cell `d`. `u` is the end of the cells in use, and `n` how many objects have
     been begun. *)
  fun look (reading as {shapes, text, stop, at, cells, skipped, ...} : reading, p, s, d, blocks, u, n) =
    let
      val form = formOf (shapes, s)
      val c = byte (text, p)
      fun set (i, x) = Array.update (cells, i, x)
      fun unexpect found = unexpected (shapes, p, s, blocks, found)
      fun length (i, k) = count (text, p + i, k, stop)

      fun integer (after, i) =
        let
          fun kept () = (set (d, i - half); Whole (after, u, n))
          fun no () = unexpect ("the integer " ^ Int.toString i)
        in
          case form of
            AnInt => kept ()
          | Anything _ => kept ()
          | ASum (constants, _) => if 0 <= i andalso i < constants then kept () else no ()
          | _ => no ()
        end

      (* An integer of `k` bytes after its code. *)
      fun wide k =
        let
          val after = if k > stop - p - 1 then short p else p + 1 + k
          fun small (j, i) = if j = k then i else small (j + 1, i * 256 + byte (text, p + 1 + j))
          val high = byte (text, p + 1)
        in
          if k < 4 orelse k = 4 andalso roomy
          then integer (after, small (1, if high < 128 then high else high - 256))
          else long (after, k)
        end

      (* The same where it may be too large for an int. *)
      and long (after, k) =
        let
          val w = signed (text, p + 1, k)
          val i = Word64.toLargeIntX w
          val limit = IntInf.fromInt half
          (* no object of OCaml's, so it takes no number *)
          fun large () =
            (set (u + 1, tagInt); set (u + 2, p); set (d, u + 1); Whole (after, u + 3, n))
        in
          if k = 8 andalso Word64.~>> (Word64.<< (w, 0w1), 0w1) <> w
          then wrong (p, "an integer of more than 63 bits")
          else if IntInf.~ limit <= i andalso i < limit then integer (after, IntInf.toInt i)
          else
            case form of
              AnInt => large ()
            | Anything _ => large ()
            | _ => unexpect ("the integer " ^ IntInf.toString i)
        end

      fun block (first, tag, size) =
        let
          fun no () = unexpect ("a block of tag " ^ Int.toString tag ^ " and size " ^ Int.toString size)
          fun one a =
            if size > stop - first then short p
            else if size > mostFields then wrong (p, "a block of more fields than this machine counts")
            else Block (first, tag, size, a)
          fun none () = if tag = 0 then (set (d, empty); Whole (first, u, n)) else no ()
        in
          case form of
            ASum (_, blocks) =>
              if size > 0 andalso tag < Vector.length blocks andalso #1 (Vector.sub (blocks, tag)) = size
              then one (#2 (Vector.sub (blocks, tag)))
              else no ()
          | AnArray r => if size = 0 then none () else if tag = 0 then one (~1 - r) else no ()
          | Anything r => if size = 0 then none () else if tag < tagOther then one (~1 - r) else no ()
          | Floats => if size = 0 then none () else no ()
          | _ => no ()
        end

      (* An object that is no block, whose bytes are before `after`: these cells
         after its note, if it `isDue`. *)
      fun plain (after, what, isDue, contents) =
        if after > stop then short p
        else if isDue orelse (case form of Anything _ => true | _ => false) then
          let val newEnd = List.foldl (fn (x, i) => (set (i, x); i + 1)) (u + 1) contents
          in
            set (u, s + 1);
            set (d, u + 1);
            Array.update (at, n, u + 1);
            Whole (after, newEnd, n + 1)
          end
        else unexpect what

      fun bytes (first, size) =
        if size > stop - first then short p
        else
          plain (first + size, "a string", case form of AString => true | _ => false,
                 [tagString, first, size])

      fun float () = plain (p + 9, "a float", case form of AFloat => true | _ => false, [tagFloat, p])

      fun floats (first, size, high) =
        if size > (stop - first) div 8 then short p
        else
          plain (first + 8 * size, "an array of floats", case form of Floats => true | _ => false,
                 [tagFloats, first, size, high])

      fun boxed () =
        let
          val after = afterBoxed (text, p, stop)
          val letter = String.sub (text, p + 2)
        in
          plain (after, "a boxed integer _" ^ str letter, case form of Boxed c => c = letter | _ => false,
                 [tagBoxed, p])
        end

      (* `back` is how many objects it is back to the one that is meant. *)
      fun shared (after, back) =
        if back = 0 orelse back > n then wrong (p, "a reference to an object that is not there")
        else
          let val v = Array.sub (at, n - back)
          in
            if v = 0 then wrong (p, "a reference to an object that was read over")
            else if Array.sub (cells, v - 1) = 0 then wrong (p, "a value that contains itself")
            else if Array.sub (cells, v - 1) = s + 1 orelse holds (reading, [(v, s)])
            then (set (d, v); Whole (after, u, n))
            else unexpect "a reference to an object of another shape"
          end

      fun skip () =
        let val (after, m) = over (text, stop, p, 1, n)
        in
          skipped := !skipped + (m - n);
          set (d, ~half);
          Whole (after, u, m)
        end
    in
      case form of
        ReadOver => skip ()
      | _ =>
          if c >= 0x80 then block (p + 1, c mod 16, c div 16 - 8)
          else if c >= 0x40 then integer (p + 1, c - 0x40)
          else if c >= 0x20 then bytes (p + 1, c - 0x20)
          else
            case c of
              0 => wide 1
            | 1 => wide 2
            | 2 => wide 4
            | 3 => wide 8
            | 4 => shared (p + 2, length (1, 1))
            | 5 => shared (p + 3, length (1, 2))
            | 6 => shared (p + 5, length (1, 4))
            | 0x14 => shared (p + 9, length (1, 8))
            | 8 => block (p + 5, length (4, 1), length (1, 3) div 4)
            | 0x13 => block (p + 9, length (8, 1), length (1, 7) div 4)
            | 9 => bytes (p + 2, length (1, 1))
            | 0xA => bytes (p + 5, length (1, 4))
            | 0x15 => bytes (p + 9, length (1, 8))
            | 0xB => float ()
            | 0xC => float ()
            | 0xD => floats (p + 2, length (1, 1), 1)
            | 0xE => floats (p + 2, length (1, 1), 0)
            | 0xF => floats (p + 5, length (1, 4), 1)
            | 7 => floats (p + 5, length (1, 4), 0)
            | 0x16 => floats (p + 9, length (1, 8), 1)
            | 0x17 => floats (p + 9, length (1, 8), 0)
            | 0x12 => boxed ()
            | 0x19 => boxed ()
            | _ => noCode (p, c)
    end

  (* Reads the value that begins at `first` and whose shape is at `root` in
     `fields`: the place after it, and how many objects it has.

     The block that is being read has its next cell at `d` and its end at
     `ends`; the shape of that cell is at `r` in `fields`, and that of the one
     after it at `r + stride`. The rest is as `look` has it. What is met often
     is done here, and all else by `look`. *)
  fun fill (reading as {shapes, text, stop, at, cells, ...} : reading, first, root) =
    let
      val {rows, fields, ...} = shapes

      fun go (p, d, ends, r, stride, blocks, u, n) =
        if d = ends then
          case blocks of
            Outside => (p, n)
          | Inside (v, s, d, ends, r, stride, blocks) =>
              (Array.update (cells, v - 1, s + 1);
               go (p, d, ends, r, stride, blocks, u, n))
        else if p >= stop then short p
        else
          let
            val s = Array.sub (fields, r)
            val c = byte (text, p)
            val a = Array.sub (rows, s + c)
          in
            if a = 0 then closer (p, d, ends, r, stride, blocks, u, n)
            else if c >= 0x80 then
              let
                val size = c div 16 - 8
                val v = u + 1
                val newEnd = v + 1 + size
                val blocks = Inside (v, s, d + 1, ends, r + stride, stride, blocks)
              in
                Array.update (cells, v, 256 * size + c mod 16);
                Array.update (cells, d, v);
                Array.update (at, n, v);
                if a > 0 then go (p + 1, v + 1, newEnd, a, 1, blocks, newEnd, n + 1)
                else go (p + 1, v + 1, newEnd, ~1 - a, 0, blocks, newEnd, n + 1)
              end
            else if c >= 0x40 then
              (Array.update (cells, d, c - 0x40 - half);
               go (p + 1, d + 1, ends, r + stride, stride, blocks, u, n))
            else if c = 5 andalso p + 2 < stop then
              let
                val back = 256 * byte (text, p + 1) + byte (text, p + 2)
                val v = if back > n orelse back = 0 then 0 else Array.sub (at, n - back)
              in
                if v > 0 andalso Array.sub (cells, v - 1) = s + 1 then
                  (Array.update (cells, d, v);
                   go (p + 3, d + 1, ends, r + stride, stride, blocks, u, n))
                else closer (p, d, ends, r, stride, blocks, u, n)
              end
            else if c = 4 andalso p + 1 < stop then
              let
                val back = byte (text, p + 1)
                val v = if back > n orelse back = 0 then 0 else Array.sub (at, n - back)
              in
                if v > 0 andalso Array.sub (cells, v - 1) = s + 1 then
                  (Array.update (cells, d, v);
                   go (p + 2, d + 1, ends, r + stride, stride, blocks, u, n))
                else closer (p, d, ends, r, stride, blocks, u, n)
              end
            else closer (p, d, ends, r, stride, blocks, u, n)
          end

      and closer (p, d, ends, r, stride, blocks, u, n) =
        case look (reading, p, Array.sub (fields, r), d, blocks, u, n) of
          Whole (p, u, n) => go (p, d + 1, ends, r + stride, stride, blocks, u, n)
        | Block (first, tag, size, a) =>
            let
              val v = u + 1
              val newEnd = v + 1 + size
              val blocks = Inside (v, Array.sub (fields, r), d + 1, ends, r + stride, stride, blocks)
            in
              Array.update (cells, v, 256 * size + tag);
              Array.update (cells, d, v);
              Array.update (at, n, v);
              if a > 0 then go (first, v + 1, newEnd, a, 1, blocks, newEnd, n + 1)
              else go (first, v + 1, newEnd, ~1 - a, 0, blocks, newEnd, n + 1)
            end
    in
      Array.update (cells, empty - 1, 1);  (* its note, of an object that is whole *)
      go (first, cellOfValue, cellOfValue + 1, root, 0, Outside, cellOfValue + 1, 0)
    end

  (* No value needs more cells than this for each of its bytes: the one of the
     block that it is in, and of its own four at most, those of an empty string.
     So a text that needs more has blocks for whose fields there are no bytes. *)
  val mostCells = 5

  fun read (shapes : shapes, name) {text, start} =
    let
      val root =
        case List.find (fn (x, _) => x = name) (#names shapes) of
          SOME (_, {at, ...}) => at
        | NONE => raise Fail ("OCamlMarshal.read: " ^ name ^ " is not defined")

      (* The header. What it says of the size that OCaml would need is not
         looked at. With `No_sharing` its number of objects is 0. *)
      val most = String.size text
      fun noValue () = wrong (start, "no value of OCaml's Marshal begins here")
      val () = if start < 0 orelse most - start < 4 then noValue () else ()
      val () = if String.substring (text, start, 3) <> "\132\149\166" then noValue () else ()
      fun number (i, k) = count (text, start + i, k, most)
      val (first, length, objects) =
        case byte (text, start + 3) of
          0xBE => (start + 20, number (4, 4), number (8, 4))
        | 0xBF => (start + 32, number (8, 8), number (16, 8))
        | 0xBD => wrong (start, "a compressed value")
        | _ => noValue ()
      val () = if length > most - first orelse length = 0 then short start else ()
      val () = if objects > length then wrong (start, "a header with more objects than bytes") else ()
      val stop = first + length

      (* Few values need more cells than bytes: those are read again, with more
         room. *)
      fun into room =
        let
          val cells = Array.array (room, 0)
          val skipped = ref 0
          val reading : reading =
            {shapes = shapes, text = text, stop = stop, at = Array.array (length, 0),
             cells = cells, held = IntTable.new 16, skipped = skipped}
        in
          case SOME (fill (reading, first, root)) handle Subscript => NONE of
            SOME (after, n) =>
              if after <> stop then wrong (after, "bytes after the value")
              else if n <> objects andalso objects > 0 then
                wrong (start, "a header with " ^ Int.toString objects ^ " objects, and "
                              ^ Int.toString n ^ " are there")
              else
                {memory = {cells = cells, text = text}, value = Array.sub (cells, cellOfValue), stop = stop,
                 objects = n, skipped = !skipped}
          | NONE => if room > mostCells * length + 8 then short start else into (2 * room)
        end
    in
      into (length + length div 8 + 16)
    end
end

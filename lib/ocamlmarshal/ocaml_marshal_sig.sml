(* Values written by OCaml's `Marshal.to_channel`, read back and held to a
   description of their type.

   What `Marshal` writes says nothing of types: a block has a tag and a size,
   and OCaml itself believes whatever type the program that reads it names.
   So a reader here is given a `shape`, a description of the type, and each
   block that is read has the tag and the size that its place in the shape
   allows. A client then takes the value apart without a test of its own.

   ```
   val shapes = OCamlMarshal.shapes
     [("tree", Sum (1, [[Named "tree", Int, Named "tree"]]))]
   val {memory, value, ...} = OCamlMarshal.read (shapes, "tree") {text = bytes, start = 0}
   ```

   reads a value of `type tree = Leaf | Node of tree * int * tree`.

   **Sharing is kept.** An object that OCaml wrote once is one object here,
   however many others point at it, and a client can put a number of its own
   beside each (`setNote`), so as to do its work on it once.

   **Any text at all may be given.** It is read, or `Malformed` is raised: no
   length in it is believed before as many bytes are seen to be there, the
   memory taken is at most a fixed number of words for each byte, the time is
   in proportion to the length, and a value that contains itself is refused.

   Closures, objects with methods of their own, and custom blocks other than
   the boxed integers are refused, and so is what OCaml 5.1 and later compress.

   Area: Data structures, binary, and I/O *)
signature OCAML_MARSHAL =
sig
  (* ---- Shapes ---- *)

  (* The type of a value, as its blocks show it.

     * `Int`: an `int`, and with it a `char`.
     * `String`: a `string` or `bytes`.
     * `Float`: a `float` on its own; `FloatArray`: a `float array`, and a
       record whose fields are all floats.
     * `Int32`, `Int64`, `NativeInt`: the boxed integers.
     * `Enum n`: a type of `n` constructors without arguments, `bool` and
       `unit` among them.
     * `Tuple ss`: a tuple, or a record, of these fields.
     * `Sum (n, cs)`: a type of `n` constructors without arguments and of
       those with arguments in `cs`, each kind in the order of its declaration.
     * `Array s`, `List s`, `Option s`: the types of those names.
     * `Named x`: the shape that `x` names in the same table, by which a shape
       is recursive.
     * `Any`: a value that is kept and not looked at.
     * `Skipped`: a value that is read over and not kept; the integer 0 is in
       its place. Nothing that is kept may share an object with it.
     * `Never why`: no value; `why` says what would be there. *)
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

  (* A table of named shapes, made ready for reading. *)
  type shapes

  (* `shapes defs` is the table of these names. The names are what `Malformed`
     says where a value was, so a shape of any size deserves one.

     Raises: `Fail` if a name is used and not defined, defined twice, or
     defined as itself through nothing but names. *)
  val shapes : (string * shape) list -> shapes

  (* ---- Reading ---- *)

  (* What was read, in which its values are. *)
  type memory

  (* A value of a memory: an integer, or an object. Two of one memory are equal
     if they are the same integer or the same object. *)
  eqtype value

  (* Raised by `read`: where in the text, counted from 0, and what is wrong. *)
  exception Malformed of int * string

  (* `read (shapes, name) {text, start}` is the value that begins, with
     `Marshal`'s header, at `start`, held to the shape `name`.

     * `stop`: the place after it.
     * `objects`: how many objects it has, those read over among them, which is
       the number its header gives, unless it was written with `No_sharing`;
       `skipped`: how many were read over.

     Raises: `Malformed` if there is no such value there, and `Fail` if the
     table has no `name`. *)
  val read : shapes * string -> {text : string, start : int}
             -> {memory : memory, value : value, stop : int, objects : int, skipped : int}

  (* ---- Taking a value apart ----

     These trust the shape that the value was held to: asked of a value of
     another kind, each raises `Subscript` or answers with nonsense. *)

  (* `isInt v` is whether `v` is an integer, a constructor without arguments
     among them, and no object. *)
  val isInt : value -> bool

  (* `key v` is a number to know an object by in a table of a client: two objects
     of one memory have two numbers, from 1 up. *)
  val key : value -> int

  (* `int (m, v)` is the integer, or the number of the constructor without
     arguments, counted from 0.

     Raises: `Overflow` if it is no `int` of this machine. *)
  val int : memory * value -> int

  (* `word (m, v)` is the 64 bits of an integer, of a boxed one or of a float.
     A shorter one has its sign in the bits above. *)
  val word : memory * value -> Word64.word

  (* `tag (m, v)` is the tag of a block: for a value of a `Sum`, which of the
     constructors with arguments it is, counted from 0. *)
  val tag : memory * value -> int

  (* `size (m, v)` is how many fields a block has, or elements an array. *)
  val size : memory * value -> int

  (* `field (m, v, i)` is the field `i`, counted from 0.

     Raises: `Subscript` if the block has none. *)
  val field : memory * value * int -> value

  (* `string (m, v)` is the text of a string. *)
  val string : memory * value -> string

  (* `element (m, v, i)` is the 64 bits of the element `i` of a float array.

     Raises: `Subscript` if there is none. *)
  val element : memory * value * int -> Word64.word

  (* ---- Notes ---- *)

  (* `note (m, v)` is the number put beside the object `v`, 0 at first. All
     the empty arrays of a memory are one object. *)
  val note : memory * value -> int

  (* `setNote (m, v, n)` puts `n` beside the object `v`. *)
  val setNote : memory * value * int -> unit
end

(* Low-level PDF COS (Carousel Object System) object model, cycle-safe indirect
   object store, non-exponential number formatting, and text string codecs.

   Implements the PDF 1.7 and PDF 2.0 (ISO 32000-2 sections 7.2-7.3 and 7.9.2.2)
   syntax layer, including `#XX`-escaped names, literal and hexadecimal strings,
   UTF-8 / UTF-16BE / `PDFDocEncoding` text strings, and an immutable balanced
   tree store keyed by object number.

   Area: Graphics *)
signature PDF_COS =
sig
  (* ---- Types and exceptions ---- *)

  (* Indirect object reference identifying object number `objNum` and generation
     number `gen`. *)
  type obj_ref = {objNum : int, gen : int}

  (* A PDF Carousel Object System (COS) value. *)
  datatype obj =
      Null          (* The PDF null object (`null`). *)
    | Bool of bool  (* A PDF boolean object (`true` or `false`). *)
    | Int of int    (* A PDF integer object. *)
    | Real of real  (* A PDF real number object. *)
    | Str of Word8Vector.vector (* A raw PDF literal or hexadecimal byte string. *)
    | Name of string (* A decoded PDF name without its leading `/`. *)
    | Array of obj vector (* An ordered PDF array `[ ... ]`. *)
    | Dict of (string * obj) list (* A PDF dictionary `<< ... >>` of key-value pairs. *)
    | Stream of {dict : (string * obj) list, rawData : Word8Vector.vector} (* A PDF stream with dictionary and raw encoded payload bytes. *)
    | Ref of obj_ref (* An indirect object reference `objNum gen R`. *)

  (* An immutable collection of numbered PDF indirect objects. *)
  type store

  (* Structured error classification for PDF COS, filter, xref, and content errors. *)
  datatype error_code =
      SyntaxError         (* Malformed COS token, object, number, or content syntax. *)
    | InvalidHeader       (* Missing or malformed `%PDF-x.y` file header. *)
    | InvalidXref         (* Corrupt or cyclic cross-reference table or stream. *)
    | InvalidObjectStream (* Malformed `/Type /ObjStm` compressed object stream. *)
    | CyclicReference     (* Indirect reference cycle or exceeded resolution depth. *)
    | MissingObject       (* Required indirect object not found in the store. *)
    | InvalidStreamFilter (* Unsupported or malformed stream filter or predictor data. *)
    | EncryptedDocument   (* Document contains `/Encrypt` or non-Identity `/Crypt`. *)
    | LimitExceeded       (* Security cap on objects, nesting, filter chain, or bytes exceeded. *)
    | TruncatedData       (* Unexpected end of input while decoding PDF data. *)

  (* Raised when PDF COS parsing, serialization, resolution, or decoding fails. *)
  exception PdfError of {code : error_code, offset : int option, message : string}

  (* ---- Indirect object store ---- *)

  (* The empty indirect object store with next object number 1.

     Example: `objectRefs emptyStore = []` *)
  val emptyStore : store

  (* `lookup (st, r)` returns the object stored at exact reference `r`, or `NONE` if absent. *)
  val lookup : store * obj_ref -> obj option

  (* `resolve (st, ob)` follows indirect references in `st` up to depth 64.

     Unresolved references to missing objects yield `Null` per ISO 32000-2 section 7.3.10.

     Raises: `PdfError` with `CyclicReference` on reference cycles or if depth exceeds 64. *)
  val resolve : store * obj -> obj

  (* `resolveMax limit (st, ob)` follows indirect references in `st` up to `limit` hops.

     Unresolved references to missing objects yield `Null` per ISO 32000-2 section 7.3.10.

     Raises: `PdfError` with `CyclicReference` on reference cycles or if depth exceeds `limit`. *)
  val resolveMax : int -> store * obj -> obj

  (* `alloc (st, ob)` allocates a fresh generation-0 reference in `st` bound to `ob`.

     Example: `let val (st, r) = alloc (emptyStore, Int 42) in case lookup (st, r) of SOME (Int 42) => #objNum r = 1 andalso #gen r = 0 | _ => false end` *)
  val alloc : store * obj -> store * obj_ref

  (* `update (st, r, ob)` binds or replaces reference `r` in `st` with `ob`.

     Raises: `PdfError` with `SyntaxError` if `#objNum r <= 0` or `#gen r < 0`. *)
  val update : store * obj_ref * obj -> store

  (* `remove (st, r)` deletes reference `r` from `st` if present at that generation. *)
  val remove : store * obj_ref -> store

  (* `objectRefs st` returns all indirect object references in `st` in ascending order. *)
  val objectRefs : store -> obj_ref list

  (* ---- Dictionary and value accessors ---- *)

  (* `dictGet (d, key)` returns the value associated with `key` in dictionary `d`, or `NONE`. *)
  val dictGet : (string * obj) list * string -> obj option

  (* `dictSet (d, key, v)` inserts or replaces `key` with `v` in dictionary `d`. *)
  val dictSet : (string * obj) list * string * obj -> (string * obj) list

  (* `dictRemove (d, key)` removes all entries for `key` from dictionary `d`. *)
  val dictRemove : (string * obj) list * string -> (string * obj) list

  (* `asInt ob` extracts the integer payload of `Int`, or `NONE` for other objects. *)
  val asInt : obj -> int option

  (* `asReal ob` extracts a real from `Real` or widens `Int`, returning `NONE` otherwise. *)
  val asReal : obj -> real option

  (* `asName ob` extracts the decoded name string from `Name`, or `NONE` otherwise. *)
  val asName : obj -> string option

  (* `asStr ob` extracts the raw bytes from `Str`, or `NONE` otherwise. *)
  val asStr : obj -> Word8Vector.vector option

  (* `asArray ob` extracts the element vector from `Array`, or `NONE` otherwise. *)
  val asArray : obj -> obj vector option

  (* `asDict ob` extracts the entry list from `Dict`, or `NONE` otherwise. *)
  val asDict : obj -> (string * obj) list option

  (* ---- Formatting, text strings, and serialization ---- *)

  (* `formatReal x` formats `x` as fixed-decimal PDF text with ASCII `-` and no exponent.

     Clamps magnitudes below `1.0e~9` to `"0"`, formats up to 6 fractional digits,
     and strips trailing fractional zeros and decimal points.

     Raises: `PdfError` with `SyntaxError` if `x` is NaN or infinite.

     Example: `formatReal 1.0 = "1" andalso formatReal ~0.125 = "-0.125" andalso formatReal 0.00001 = "0.00001"` *)
  val formatReal : real -> string

  (* `encodeUtf8TextString s` encodes UTF-8 string `s` with a PDF 2.0 UTF-8 BOM (`EF BB BF`).

     Raises: `PdfError` with `SyntaxError` if `s` is not valid UTF-8. *)
  val encodeUtf8TextString : string -> Word8Vector.vector

  (* `encodeUtf16BeTextString s` encodes UTF-8 string `s` with a UTF-16BE BOM (`FE FF`).

     Raises: `PdfError` with `SyntaxError` if `s` is not valid UTF-8. *)
  val encodeUtf16BeTextString : string -> Word8Vector.vector

  (* `decodeTextString v` decodes a PDF text string from UTF-8 BOM, UTF-16 BOM, or `PDFDocEncoding`.

     Raises: `PdfError` with `SyntaxError` on ill-formed UTF-8 or UTF-16 byte sequences.

     Example: `decodeTextString (encodeUtf16BeTextString "Hello") = "Hello" andalso decodeTextString (encodeUtf8TextString "PDF 2.0") = "PDF 2.0"` *)
  val decodeTextString : Word8Vector.vector -> string

  (* `parseSingleObject v` parses a single complete PDF COS object from `v`.

     Raises: `PdfError` with `SyntaxError`, `TruncatedData`, or `LimitExceeded` on invalid input.

     Example: `case parseSingleObject (serializeObject (Name "A B#")) of Name "A B#" => true | _ => false` *)
  val parseSingleObject : Word8Vector.vector -> obj

  (* `serializeObject ob` serializes `ob` to canonical ASCII-safe PDF COS bytes.

     Raises: `PdfError` with `SyntaxError` if `ob` contains a non-finite `Real`. *)
  val serializeObject : obj -> Word8Vector.vector
end

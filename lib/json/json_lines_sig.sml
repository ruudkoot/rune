(* JSON Lines (NDJSON) read fast: files with a value of JSON on each line.

   `JsonStream` reads such files too, and more dialects, as events that each
   carry their place. This reader is for the files that are too long for
   that, hundreds of megabytes of short lines. It gives a line's value as a
   small tree, at about a fifth of what `Json` takes, and it lets a program
   that knows how most of its lines are written look at their text itself:

   ```
   fun loop f =
     if own (JsonLines.text f, JsonLines.start f) then loop f     (* it called JsonLines.next *)
     else if JsonLines.more f then (use (JsonLines.value f); loop f)
     else ()
   ```

   What is read is RFC 8259 to the letter: no comments, no comma too many, no
   control character in a string, no number that begins with a zero, UTF-8
   without overlong forms or surrogates, and `\u` escapes of surrogates in
   pairs only. Beyond it, an object has no name twice, and values nest no
   deeper than `Json.maxDepth`, 512.

   Area: Data formats *)
signature JSON_LINES =
sig
  (* A value, as one of `Json` is. The type is another one, so that a program
     that reads with this alone has none of the rest of the library in it. A
     `Number` is as it is written, a `String` in UTF-8, and the members of an
     `Object` are in the order of the file. *)
  datatype value =
      Null
    | Bool of bool
    | Number of string
    | String of string
    | Array of value list
    | Object of (string * value) list

  (* A file that is being read. It holds the line it is at and what was read
     ahead of it, and nothing of the lines before. *)
  type lines

  (* Raised where the file is not lines of JSON. `line` and `column` count from
     1, the column in bytes. *)
  exception Error of {line : int, column : int, why : string}

  (* `fromChunks more` is a file that `more ()` gives piece by piece, and an
     empty piece at its end. Where the pieces are cut makes no difference. *)
  val fromChunks : (unit -> string) -> lines

  (* `fromString s` is the file with the text `s`. *)
  val fromString : string -> lines

  (* `more f` is whether there is another value. It passes over empty lines. *)
  val more : lines -> bool

  (* `line f` is the number of the line that `f` is at, from 1. *)
  val line : lines -> int

  (* `value f` is the value on the line, and `f` is at the next line after it.

     A last line without its end is a line.

     Raises: `Error` if the line is not one value of JSON, or there is no
     other line.

     Example: `JsonLines.value (JsonLines.fromString "{\"a\":[1,true]}\n") = JsonLines.Object [("a", JsonLines.Array [JsonLines.Number "1", JsonLines.Bool true])]` *)
  val value : lines -> value

  (* ---- Lines read by the program itself ----

     What follows is for a program that looks at the text first and leaves to
     `value` the lines that are not written as it expects. *)

  (* `text f` is what has been read of the file from the line's start on, and
     perhaps some of what was before it. The last character is `#"\000"`, which
     is not of the file: whoever goes on only past characters that belong in a
     line stops at it, where a line is cut by the end of the text, without
     asking for the size. The next `more`, `value` or `next` may change it. *)
  val text : lines -> string

  (* `start f` is where in `text f` the line starts. *)
  val start : lines -> int

  (* `next (f, i)` says that the line was read, up to its end and with it: the
     next line starts at `i` in `text f`. *)
  val next : lines * int -> unit
end

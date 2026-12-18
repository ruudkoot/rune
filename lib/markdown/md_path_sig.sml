(* Structural Markdown document path expressions supporting heading-section
   paths, block/table/list/task indices, and typed selectors.

   Area: Text and terminals *)
signature MD_PATH =
sig
  (* A single navigation step in a Markdown document path. *)
  datatype segment =
      Section of string (* Heading section matched by slug or title, e.g. `#Architecture`. *)
    | SectionIndex of int (* 0-based section index within the current scope. *)
    | Block of int      (* 0-based block index within the current container/section. *)
    | Item of int       (* 0-based list item index inside a `List`. *)
    | TableRow of int   (* 0-based body row index inside a `Table` (`~1` for header). *)
    | TableCell of int  (* 0-based column index inside a `TableRow`. *)
    | Task of int       (* 0-based global GFM task-list item index. *)
    | Wildcard          (* `*`: all direct child sections or blocks. *)

  (* A compiled Markdown document path. *)
  type path

  (* The document root path (zero segments). *)
  val root : path

  (* `fromSegments segs` builds a `path` from explicit segments. *)
  val fromSegments : segment list -> path

  (* `segments p` returns the segment list of `p`. *)
  val segments : path -> segment list

  (* `section (p, headingOrSlug)` appends `Section headingOrSlug` to `p`. *)
  val section : path * string -> path

  (* `block (p, i)` appends `Block i` to `p`. *)
  val block : path * int -> path

  (* `isConcrete p` is `true` iff `p` contains no `Wildcard` segments. *)
  val isConcrete : path -> bool

  (* `equal (p1, p2)` tests structural path equality. *)
  val equal : path * path -> bool

  (* `parse s` parses a Markdown path such as `"#Architecture/Parsing"`,
     `"section[0].block[2]"`, `"block[3].row[1].cell[0]"`, or `"task[0]"`.

     Raises: `MdPos.MdError` (`Path`) on invalid syntax.

     Example: `MdPath.toString (MdPath.parse "#Setup/Install") = "#Setup/Install"` *)
  val parse : string -> path

  (* `toString p` renders `p` in canonical Markdown path syntax. *)
  val toString : path -> string

  (* `getBlock (p, doc)` returns the block matched by concrete path `p`, or `NONE`. *)
  val getBlock : path * MdAst.document -> MdAst.block option

  (* `getSection (p, doc)` returns `(headingBlock, bodyBlocks)` for section path `p`. *)
  val getSection : path * MdAst.document -> (MdAst.block * MdAst.block list) option

  (* `exists (p, doc)` is `true` iff `p` matches a node in `doc`. *)
  val exists : path * MdAst.document -> bool
end

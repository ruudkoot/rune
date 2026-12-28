(* Structural addressing over SGML trees and lossless CST documents.

   Supports `#id` (`nameloc`), `/gi[n]/@attr`, concurrent instance `^(dtd)/...`,
   and 1-based integer `treeloc` coordinates for future HyTime/DSSSL alignment.

   Area: XML and Web *)
signature SGML_PATH =
sig
  (* A single addressing step in an SGML structural path. *)
  datatype step =
      ById of string
    | ChildGi of string * int option
    | ChildIndex of int
    | Attr of string
    | TextNode of int
    | CommentNode of int
    | PINode of int
    | Concur of string

  (* A sequence of addressing steps from document root or `#id` anchor. *)
  type path = step list

  (* `parse s` parses a structural path string (e.g. `"/book/chapter[2]/title"`
     or `"#intro/para[1]/@id"`).

     Example: `SgmlPath.toString (SgmlPath.parse "/book/chapter[2]/title") = "/book/chapter[2]/title"` *)
  val parse : string -> path

  (* `toString p` formats `p` in canonical path syntax. *)
  val toString : path -> string

  (* `treeLoc coords` builds a HyTime-compatible 1-based child-index path.

     Example: `SgmlPath.treeLoc [1, 2] = [SgmlPath.ChildIndex 1, SgmlPath.ChildIndex 2]` *)
  val treeLoc : int list -> path

  (* `get (p, doc)` returns the first element matching `p`, or `NONE`. *)
  val get : path * Sgml.document -> Sgml.element option

  (* `getAll (p, doc)` returns all elements matching `p` in document order. *)
  val getAll : path * Sgml.document -> Sgml.element list

  (* `exists (p, doc)` is `true` iff `p` matches at least one element (or
     attribute when `p` ends in `@attr`) in `doc`.

     Example: `SgmlPath.exists (SgmlPath.parse "/doc/p", Sgml.parseWith SgmlConfig.webSgml "<doc><p>hi</p></doc>")` *)
  val exists : path * Sgml.document -> bool

  (* `findElements p doc` returns all elements matching `p` in document order. *)
  val findElements : path -> Sgml.document -> Sgml.element list

  (* `findFirst p doc` returns the first element matching `p`, or `NONE`. *)
  val findFirst : path -> Sgml.document -> Sgml.element option

  (* `findAttr p doc` returns the attribute value selected by an `@attr` path. *)
  val findAttr : path -> Sgml.document -> string option
end

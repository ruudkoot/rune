(* Recursive-descent and Pratt-precedence parser for SSAS 2005+ / Mondrian MDX
   statements (`SELECT`, `DRILLTHROUGH`, `UPDATE CUBE`), standalone MDX
   expressions, MUN identifiers, and pass-based `SCOPE`/`FREEZE` MDX scripts.

   Area: Databases *)
signature MDX_PARSE =
sig
  (* Source span pointing into parsed MDX input. *)
  type span = {line : int, col : int, offset : int}

  (* Raised on lexical, syntax, or nesting-depth errors in MDX input. *)
  exception SyntaxError of {span : span, message : string}

  (* `parse s` parses a single MDX statement (`SELECT`, `DRILLTHROUGH`, or `UPDATE CUBE`) under `CubeVal.defaultLimits`.

     Raises: `SyntaxError` on invalid syntax or exceeded depth/size limits. *)
  val parse : string -> MdxAst.statement

  (* `parseWith limits s` parses a single MDX statement enforcing `limits`. *)
  val parseWith : CubeVal.limits -> string -> MdxAst.statement

  (* `parseSelect s` parses an MDX `SELECT` query directly.

     Raises: `SyntaxError` if `s` is not a `SELECT` statement. *)
  val parseSelect : string -> MdxAst.select_query

  (* `parseExpr s` parses a standalone MDX expression (such as a `WITH MEMBER` formula). *)
  val parseExpr : string -> MdxAst.expr

  (* `parseMun s` parses a bracketed or dotted MDX unique name (`[Date].[Fiscal].&[2026]`). *)
  val parseMun : string -> MdxAst.mun_segment list

  (* `parseScript s` parses a semicolon-delimited pass-based MDX cube script (`CALCULATE; SCOPE(...); ...`). *)
  val parseScript : string -> MdxAst.script_stmt list

  (* `parseScriptWith limits s` parses an MDX cube script enforcing `limits`. *)
  val parseScriptWith : CubeVal.limits -> string -> MdxAst.script_stmt list
end

(* RFC 9110 section 8.3.1 Media Type parser, formatter, and `Accept` content
   negotiation shared across `lib/http`, `lib/rdf/http`, `lib/jsonrpc`,
   `lib/xinclude`, and `lib/xproc`.

   Area: XML and Web *)
signature MEDIA_TYPE =
sig
  (* A parsed RFC 9110 media type (`type/subtype; param=value ...`). *)
  type t = {
    type_ : string,
    subtype : string,
    params : (string * string) list
  }

  (* A parsed `Accept` media-range entry with quality weight `q` in `[0.0, 1.0]`. *)
  type accept_range = {
    mediaType : t,
    q : real
  }

  (* `parse s` parses an RFC 9110 media type (normalizing `type_`, `subtype`, and parameter names to ASCII lowercase), or `NONE`.

     Example: `case MediaType.parse "Text/HTML; Charset=UTF-8" of SOME mt => #type_ mt = "text" andalso #subtype mt = "html" andalso MediaType.param (mt, "charset") = SOME "UTF-8" | NONE => false` *)
  val parse : string -> t option

  (* `toString mt` formats `mt` in canonical RFC 9110 syntax (quoting parameter values when required). *)
  val toString : t -> string

  (* `essence mt` returns `"type/subtype"` without parameters. *)
  val essence : t -> string

  (* `param (mt, name)` looks up parameter `name` (ASCII case-insensitively) in `mt`. *)
  val param : t * string -> string option

  (* `parseAccept header` parses an RFC 9110 `Accept` header sorted by descending quality `q` and specificity. *)
  val parseAccept : string -> accept_range list

  (* `negotiate {accept, offered}` selects the best matching media type from `offered` according to `accept`, or `NONE`. *)
  val negotiate : {accept : string, offered : t list} -> t option
end

(* XML Path Language (XPath) 3.1 compiler and typed sequence evaluator over
   `lib/xdm` with Functions and Operators 3.1.

   Supports the full W3C XPath 3.1 grammar with zero reserved keywords,
   EQNames, nested comments, all 13 axes, higher-order functions, maps,
   arrays, collations, and F&O 3.1 built-ins (`fn:`, `math:`, `map:`,
   `array:`, `xs:`). External resource resolution defaults to `Deny` with
   configurable step, call depth and regex limits.

   Area: XML and Web *)
signature XPATH =
sig
  (* Immutable static context holding namespaces, base URI, default collation
     and statically registered functions. *)
  type static_context

  (* Immutable dynamic context holding focus, variables, resource resolver,
     limits, collations and extension hooks. *)
  type dynamic_context

  (* A parsed and namespace-resolved XPath 3.1 expression ready for evaluation. *)
  type compiled_expr

  (* Resource resolver callbacks supplying external documents, unparsed text
     and collections to `fn:doc`, `fn:unparsed-text` and `fn:collection`. *)
  type resource_resolver = {
    loadDoc : Uri.t -> Xdm.node option,
    loadText : Uri.t * Encoding.scheme option -> string option,
    loadCollection : Uri.t option -> Xdm.seq option
  }

  (* Configurable evaluation budgets guarding against unbounded loops, deep
     recursion and regex backtracking. `NONE` disables the bound. *)
  type limits = {
    maxSteps : int option,
    maxCallDepth : int option,
    maxRegexSteps : int option
  }

  (* Raised on static syntax/binding errors (`XPST*`), type errors (`XPTY*`),
     dynamic errors (`XPDY*`, `XQDY*`) and F&O 3.1 errors (`FO*`, `SE*`). *)
  exception XPathError of {
    code : XmlName.qname,
    message : string,
    span : XmlPos.span option
  }

  (* `errorQName localName` builds the standard `err:` error QName for
     `localName` in `http://www.w3.org/2005/xqt-errors`.

     Example: `#localName (errorQName "XPST0003") = "XPST0003"` *)
  val errorQName : string -> XmlName.qname

  (* ---- Static context ---- *)

  (* Default XPath 3.1 static context with standard `xml`, `xs`, `fn`, `math`,
     `map`, `array`, `err` and `output` prefix bindings.

     Example: `evalString (Xdm.fromDocument (Xml.parse "<a/>")) "1 + 2" = "3"` *)
  val defaultStatic : static_context

  (* `withNamespace (prefix, uri) sc` binds namespace `prefix` to `uri` in `sc`. *)
  val withNamespace : string * string -> static_context -> static_context

  (* `withDefaultElementNs uriOpt sc` sets the default element/type namespace in `sc`. *)
  val withDefaultElementNs : string option -> static_context -> static_context

  (* `withDefaultFunctionNs uri sc` sets the default function namespace in `sc`. *)
  val withDefaultFunctionNs : string -> static_context -> static_context

  (* `withBaseUri u sc` sets the static base URI of `sc` to `u`. *)
  val withBaseUri : Uri.t -> static_context -> static_context

  (* `withDefaultCollation uri sc` sets the default collation URI of `sc`. *)
  val withDefaultCollation : string -> static_context -> static_context

  (* `withFullText b sc` toggles Full Text 3.0 extension syntax in `sc`. *)
  val withFullText : bool -> static_context -> static_context

  (* `withStaticFunction (name, arity, f) sc` registers custom function `name#arity` on `sc`. *)
  val withStaticFunction : XmlName.qname * int * (dynamic_context * Xdm.seq list -> Xdm.seq) -> static_context -> static_context

  (* ---- Dynamic context ---- *)

  (* Default offline-safe dynamic context with `Deny` resolver and standard limits.

     Example: `not (isSome (contextItemOf defaultDynamic))` *)
  val defaultDynamic : dynamic_context

  (* `withContextItem item dc` sets the context item of `dc` to `item` with focus `(1, 1)`. *)
  val withContextItem : Xdm.item -> dynamic_context -> dynamic_context

  (* `withContextPosition (pos, size) dc` sets `fn:position()` and `fn:last()` on `dc`. *)
  val withContextPosition : int * int -> dynamic_context -> dynamic_context

  (* `withCurrentItem item dc` sets the XSLT `fn:current()` item hook on `dc`. *)
  val withCurrentItem : Xdm.item -> dynamic_context -> dynamic_context

  (* `withCurrentDateTime dt dc` pins `fn:current-dateTime()` and implicit timezone on `dc`. *)
  val withCurrentDateTime : XdmAtomic.date_time -> dynamic_context -> dynamic_context

  (* `withVariable (name, value) dc` binds external variable `$name` to `value` in `dc`. *)
  val withVariable : XmlName.qname * Xdm.seq -> dynamic_context -> dynamic_context

  (* `withResolver r dc` installs resource resolver `r` on `dc`. *)
  val withResolver : resource_resolver -> dynamic_context -> dynamic_context

  (* `withLimits lim dc` sets step, recursion depth and regex limits `lim` on `dc`. *)
  val withLimits : limits -> dynamic_context -> dynamic_context

  (* `withStaticBaseUri u dc` overrides the static base URI exposed to `fn:static-base-uri()` on `dc`. *)
  val withStaticBaseUri : Uri.t -> dynamic_context -> dynamic_context

  (* `withCollation (uri, cmp) dc` registers a custom collation comparator `cmp` under `uri`. *)
  val withCollation : string * (string * string -> order) -> dynamic_context -> dynamic_context

  (* `withCustomFunction (name, arity, f) dc` registers custom function `name#arity` on `dc`. *)
  val withCustomFunction : XmlName.qname * int * (dynamic_context * Xdm.seq list -> Xdm.seq) -> dynamic_context -> dynamic_context

  (* `withTransformHook h dc` installs the callback `h` invoked by `fn:transform()`. *)
  val withTransformHook : (Xdm.xdm_map -> Xdm.xdm_map) -> dynamic_context -> dynamic_context

  (* `withTypeCheckHook h dc` installs user-defined atomic type predicate `h` for `instance of` and `cast as`. *)
  val withTypeCheckHook : (XmlName.qname * XdmAtomic.atomic -> bool) -> dynamic_context -> dynamic_context

  (* ---- Dynamic context inspection ---- *)

  (* `staticBaseUriOf dc` returns the static base URI configured on `dc`, if any. *)
  val staticBaseUriOf : dynamic_context -> Uri.t option

  (* `contextItemOf dc` returns the current context item of `dc`, if any. *)
  val contextItemOf : dynamic_context -> Xdm.item option

  (* `contextPositionOf dc` returns `(position, last)` of `dc`. *)
  val contextPositionOf : dynamic_context -> int * int

  (* `currentItemOf dc` returns the XSLT `current()` item configured on `dc`, if any. *)
  val currentItemOf : dynamic_context -> Xdm.item option

  (* `variableOf (dc, name)` looks up the binding of variable `$name` in `dc`. *)
  val variableOf : dynamic_context * XmlName.qname -> Xdm.seq option

  (* `resolverOf dc` returns the resource resolver configured on `dc`. *)
  val resolverOf : dynamic_context -> resource_resolver

  (* `limitsOf dc` returns the evaluation limits configured on `dc`. *)
  val limitsOf : dynamic_context -> limits

  (* ---- Compilation and evaluation ---- *)

  (* `compile sc expr` parses and resolves XPath 3.1 expression `expr` under `sc`.

     Raises: `XPathError` (`XPST0003`, `XPST0081`, `XQST0039`) on syntax or
     static binding errors. *)
  val compile : static_context -> string -> compiled_expr

  (* `evaluate dc expr` evaluates compiled expression `expr` under dynamic context `dc`.

     Raises: `XPathError` on dynamic, type, F&O or budget-limit errors.

     Example: `Xdm.count (evaluate defaultDynamic (compile defaultStatic "1 to 5")) = 5` *)
  val evaluate : dynamic_context -> compiled_expr -> Xdm.seq

  (* `eval node expr` compiles and evaluates `expr` with `node` as context item.

     Raises: `XPathError` on syntax, type or evaluation errors.

     Example: `Xdm.count (eval (Xdm.fromDocument (Xml.parse "<r><a/><a/></r>")) "//a") = 2` *)
  val eval : Xdm.node -> string -> Xdm.seq

  (* `evalBool node expr` evaluates `expr` on `node` and returns its effective boolean value.

     Raises: `XPathError` on syntax, type or evaluation errors.

     Example: `evalBool (Xdm.fromDocument (Xml.parse "<r><x>10</x></r>")) "/r/x = 10"` *)
  val evalBool : Xdm.node -> string -> bool

  (* `evalString node expr` evaluates `expr` on `node` and returns its `fn:string()` value.

     Raises: `XPathError` on syntax, type or evaluation errors.

     Example: `evalString (Xdm.fromDocument (Xml.parse "<r><a>hi</a><b>!</b></r>")) "string-join(//*/text(), '')" = "hi!"` *)
  val evalString : Xdm.node -> string -> string
end

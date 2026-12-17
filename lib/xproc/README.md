# XProc

<!-- Area: XML and Web -->

XProc 3.0 XML Pipeline Language compiler, multi-content-type port scheduler,
and Standard Step Library over `lib/xml`, `lib/xinclude`, `lib/xdm`,
`lib/xpath`, `lib/xsd`, `lib/relaxng`, `lib/xquery`, and `lib/xslt`.

`XProc` compiles `<p:declare-step>` and `<p:library>` documents with
`<p:import>`, user-defined subpipelines, implicit section 5.1 primary port
wiring, Attribute and Text Value Templates, static dependency graph
construction with `err:XS0001` cycle detection, compound steps (`p:for-each`,
`p:viewport`, `p:choose`, `p:if`, `p:group`, `p:try`/`p:catch`/`p:finally`),
multi-content-type ports (XML, JSON, text, and binary), the XProc 3.0 Standard
Step Library including `p:xinclude` (with custom `xpath()` scheme), `p:xslt`,
`p:xquery`, `p:validate-with-xml-schema`, `p:validate-with-dtd`,
`p:validate-with-relax-ng`,
`p:cast-content-type`, JSON and text steps, SHA-256/HMAC hashing, Base64
encoding, default-deny sandboxed I/O (`p:load`, `p:store`, `p:http-request`,
`p:os-exec`), and a pluggable `p:xsl-formatter` callback hook.

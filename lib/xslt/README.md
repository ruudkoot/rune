# XSLT

<!-- Area: Text and terminals -->

XSL Transformations (XSLT) 3.0 compiler, package linker, and transformation
engine over `lib/xml`, `lib/xdm`, and `lib/xpath`.

`Xslt` compiles `<xsl:stylesheet>`, `<xsl:transform>`, simplified literal
result element stylesheets, and `<xsl:package>` modules with `<xsl:include>`,
`<xsl:import>`, `<xsl:use-package>`, `<xsl:accept>`, `<xsl:override>`, static
parameters, `use-when` conditional compilation, and compile-time shadow
attributes. It implements XSLT 3.0 pattern matching with exact section 6.4
default priorities (including predicate patterns for JSON maps, arrays, and
atomic items), modes with `on-no-match` and `on-multiple-match`, template
dispatch, `<xsl:for-each-group>`, `<xsl:iterate>`, `<xsl:merge>`,
`<xsl:accumulator>`, `<xsl:try>`/`<xsl:catch>`, `<xsl:key>`, `<xsl:number>`,
`<xsl:analyze-string>`, `<xsl:result-document>`, `<xsl:output>` and character
maps mapped onto `XdmSerialize`, Text and Attribute Value Templates, and
sandbox-gated `<xsl:evaluate>`.

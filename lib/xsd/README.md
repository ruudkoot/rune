# XML Schema

<!-- Area: Text and terminals -->

XML Schema Definition Language (XSD) 1.1 Part 1 (Structures) and Part 2
(user-defined Datatypes, facets and assertions) compiler, Counting Automaton
content-model engine, weakened UPA checker, identity-constraint evaluator, and
PSVI annotator over `lib/xml`, `lib/xdm`, `lib/xpath`, and `lib/regex`.

`Xsd` compiles `<xs:schema>` documents with `<xs:include>` (including chameleon
namespace adaptation), `<xs:import>` with circular-import termination,
`<xs:redefine>`, XSD 1.1 `<xs:override>`, `<xs:attributeGroup>`, `<xs:group>`,
multi-head substitution groups, `abstract`/`block`/`final`, `defaultAttributes`,
and `<xs:defaultOpenContent>`. Simple types support restriction, `<xs:list>`,
`<xs:union>`, all twelve XSD 1.1 constraining facets (`length`, `minLength`,
`maxLength`, `pattern` via `Regex.Xsd1_1`, `enumeration`, `whiteSpace`,
`maxInclusive`, `maxExclusive`, `minInclusive`, `minExclusive`, `totalDigits`,
`fractionDigits`, `explicitTimezone`), and XSD 1.1 `<xs:assertion>` binding
`$value` in `XPath`.

Complex content models compile to Counting Automata with explicit counter
registers so arbitrary `minOccurs`/`maxOccurs` bounds (such as
`maxOccurs="100000"`) compile and validate without state unfolding, alongside
extended XSD 1.1 `<xs:all>`, `<xs:openContent>` (`interleave`/`suffix`),
negative wildcards (`notNamespace`, `notQName`), Element Declarations
Consistent (EDC), and XSD 1.1 weakened Unique Particle Attribution (UPA).
Validation evaluates `<xs:alternative>` on isolated childless/ancestorless
element stubs, `<xs:assert>` on ancestor-isolated PSVI subtrees, and
`xs:unique`/`xs:key`/`xs:keyref` with XSD typed tuple equality, returning a
PSVI-annotated `Xdm.node` from `validateDocument`, single-pass `validateStream`,
and `validateNode`.

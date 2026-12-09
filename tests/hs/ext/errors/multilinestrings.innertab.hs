-- MultilineStrings: GHC's testsuite, parser/should_fail/MultilineStringsInnerTab:
-- a tab in a multiline string other than in a line's indentation, as in
-- an ordinary string (2.6's graphic and space).
-- GHC 9.14.1 refuses it too (its .stderr; 9.4.7 has no MultilineStrings).
x :: String
x =
  """
  ab	sadf
  """

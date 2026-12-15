-- MultilineStrings: GHC's testsuite, parser/should_fail/MultilineStringsUnterminated:
-- no `"""` closes the string, which runs to the end of the file.
-- GHC 9.14.1 refuses it too (its .stderr; 9.4.7 has no MultilineStrings).
x :: String
x =
  """
  test

y :: Int
y = 0

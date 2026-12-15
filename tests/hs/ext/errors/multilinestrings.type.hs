-- MultilineStrings: GHC's testsuite, parser/should_fail/MultilineStringsError:
-- a multiline string where an Int is wanted.
-- GHC 9.14.1 refuses it too (its .stderr; 9.4.7 has no MultilineStrings).
module Main (main) where

x :: Int
x =
  """
  this is
  a test
  """

main :: IO ()
main = print x

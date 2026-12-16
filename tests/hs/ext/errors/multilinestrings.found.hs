-- MultilineStrings: a multiline string where the parser wants a module's
-- name, which its message shows to the end of the string's first line.
-- GHC 9.14.1 refuses it too (9.4.7 has no MultilineStrings).
module Main (main) where

import """
  Prelude
  """

main :: IO ()
main = return ()

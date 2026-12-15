-- A field's `~` is a prefix occurrence, `~t`, with no space after it
-- (GHC's proposal 229).
-- GHC 9.4.7 refuses it too: "Not a data constructor: `~'".
module Main (main) where

data T = T ~ Int

main :: IO ()
main = case T 1 of T n -> print n

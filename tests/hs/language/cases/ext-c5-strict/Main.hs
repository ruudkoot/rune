-- Strict with StrictData, which it implies, turned off after it (the
-- roadmap's C5): accepted, as GHC accepts it, and a field's `~`, which only
-- StrictData allows, refused, the message naming both.
module Main (main) where

data T = T ~Int

main :: IO ()
main = case T 1 of T n -> print n

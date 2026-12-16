-- A strict binding of an instance's method, which GHC takes for one of the
-- top level.
-- GHC 9.4.7 refuses it too: "Top-level strict bindings aren't allowed".
module Main (main) where

data T = T

instance Show T where
  !show = \_ -> "T"

main :: IO ()
main = print T

-- A strict binding at the top level, which has no body to force it before
-- (GHC's strict.rst, SPLIT-STRICT).
-- GHC 9.4.7 refuses it too: "Top-level strict bindings aren't allowed".
module Main (main) where

!x = 3 :: Int

main :: IO ()
main = print x

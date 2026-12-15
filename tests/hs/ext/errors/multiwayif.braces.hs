-- MultiWayIf: guards in braces have no semicolons between them, as in
-- GHC's grammar (`'{' gdpats '}'`). GHC 9.4.7 refuses it too ("parse error
-- on input ';'").
module Main (main) where

sign :: Int -> String
sign n = if { | n < 0 -> "negative"; | otherwise -> "other" }

main :: IO ()
main = putStrLn (sign 1)

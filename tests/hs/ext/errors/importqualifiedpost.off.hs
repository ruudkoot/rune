-- Without ImportQualifiedPost `qualified` comes before the module's name
-- (5.3).
-- GHC 9.4.7 refuses it too, with Data.Char for the Report's Char.
module Main (main) where

import Char qualified as C

main :: IO ()
main = putStrLn (map C.toUpper "post")

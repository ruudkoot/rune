-- ImportQualifiedPost: `qualified` before and after the module's name; GHC
-- 9.4.7 refuses this too ("Multiple occurrences of 'qualified'"), with
-- Data.Char for the Report's Char.
module Main (main) where

import qualified Char qualified as C

main :: IO ()
main = putStrLn (map C.toUpper "post")

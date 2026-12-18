-- ImportQualifiedPost: `import M qualified [as N]`, the import
-- `import qualified M [as N]` is.
-- GHC 9.4.7 prints the same, with Data.Char and Data.List for the Report's
-- Char and List.
module Main (main) where

import Char qualified as C
import List qualified
import Prelude

main :: IO ()
main = do
  putStrLn (map C.toUpper "post")
  print (List.sort [3, 1, 2 :: Int])

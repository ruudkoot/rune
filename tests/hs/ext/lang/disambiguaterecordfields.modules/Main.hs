-- DisambiguateRecordFields: `side` is a field of Shapes' Square, a field
-- of Boxes' Box in scope only qualified, and a function of Main's, and
-- ambiguous alone. A construction's and a pattern's `side` is the field of
-- the constructor's type, written unqualified in a record of a constructor
-- qualified alike; an update's is among the fields alone. GHC 9.4.7
-- prints the same.
module Main (main) where

import Shapes
import Boxes (Box (Box, depth))
import qualified Boxes as B

side :: [a] -> Int
side = length

area :: Square -> Int
area Square {side = s} = s * s

volume :: Box -> Int
volume B.Box {side = s, depth = d} = s * s * d

main :: IO ()
main = do
  let sq = Square {side = 3}
      bx = B.Box {side = 2, depth = 5}
  print (area sq, volume bx, sq {side = 4}, Box 1 1, Main.side "abc")

-- rows: lib.dataix.inst.ixa1cixa2cixa3cixa4cixa5eqgtixa1ca2ca3ca4ca5 lib.dataix.inst.ixa1cixa2cixa3cixa4eqgtixa1ca2ca3ca4 lib.dataix.inst.ixa1cixa2cixa3eqgtixa1ca2ca3 lib.dataix.inst.ixgeneralcategory lib.dataix.inst.ixiomode lib.dataix.inst.ixseekmode lib.dataarray.data.array lib.datacomplex.data.complex
-- Report 2010 19: Data.Ix exports the class Ix, with instances for tuples (three, four and five here; 19.2's list
-- goes to 15, which tests/hs2010/library/IxTuple15.hs holds), GeneralCategory, IOMode and SeekMode; and Data.Array's
-- Array and Data.Complex's Complex are declared as the Report gives them.
module Main (main) where

import qualified Data.Ix as X
import Data.Char (GeneralCategory (..))
import System.IO (IOMode (..), SeekMode (..))
import Data.Array (Array, listArray, (!), bounds)
import Data.Complex (Complex ((:+)), realPart, imagPart)

-- a user's instance of the class Data.Ix exports
data Two = One | Other deriving (Eq, Ord, Show)
instance X.Ix Two where
  range (a, b) = [x | x <- [One, Other], a <= x, x <= b]
  index (a, _) x = (if x == Other then 1 else 0) - (if a == Other then 1 else 0)
  inRange (a, b) x = a <= x && x <= b

main :: IO ()
main = do
  print (X.range ((0, 'a', False), (1, 'b', True)) :: [(Int, Char, Bool)])
  print (X.index ((0, 0, 0, 0), (1, 1, 1, 1)) (1, 0, 1, 0 :: Int), X.rangeSize ((0, 0, 0, 0, 0), (1, 2, 1, 1, 1 :: Int)))
  print (X.inRange ((0, 0, 0, 0, 0), (1, 1, 1, 1, 1)) (1, 1, 2, 1, 1 :: Int))
  print (X.range (Space, Control), X.index (UppercaseLetter, NotAssigned) Format, X.inRange (Space, Space) Control)
  print (X.range (ReadMode, ReadWriteMode), X.index (ReadMode, AppendMode) AppendMode, X.inRange (ReadMode, WriteMode) AppendMode)
  print (X.range (AbsoluteSeek, SeekFromEnd), X.index (AbsoluteSeek, SeekFromEnd) RelativeSeek, X.rangeSize (RelativeSeek, SeekFromEnd))
  print (X.range (One, Other), X.index (One, Other) Other, X.rangeSize (Other, One))
  let a = listArray (One, Other) "xy" :: Array Two Char
  print (a ! Other, bounds a)
  let z = 1.5 :+ (-2) :: Complex Double
  print (z, realPart z, imagPart z)

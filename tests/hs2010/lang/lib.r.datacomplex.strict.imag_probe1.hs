-- Report 13: :+ is strict: a bottom imaginary part makes the number bottom.
module Main (main) where

import Data.Complex as Complex

main :: IO ()
main = do
  putStrLn "probe"
  print ((1 :+ undefined :: Complex Double) `seq` ())

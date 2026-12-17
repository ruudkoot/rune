module Main (main) where
import Lib
main :: IO ()
main = print (inc (1 :: Int), inc 1.5, scale 2 (3 :: Integer), scale 0.5 3, big :: Int, big :: Integer)

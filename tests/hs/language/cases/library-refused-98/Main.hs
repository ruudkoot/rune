module Main (main) where
import Old (twice)

main :: IO ()
main = print (twice [1, 2 :: Int])

-- MultiWayIf on, then off, by -X: the last step wins.
module Main (main) where

main :: IO ()
main = putStrLn (if | 1 > (0 :: Int) -> "yes" | otherwise -> "no")

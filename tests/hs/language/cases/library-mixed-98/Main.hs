module Main (main) where
import Data.List (sort)
import Old (fact, hex)

main :: IO ()
main = print (sort [fact 5, 3, 7], hex 255)

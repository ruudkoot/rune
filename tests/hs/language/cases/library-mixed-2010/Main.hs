module Main (main) where
import New (f, g, sorted)

fact :: Integer -> Integer
fact 0 = 1
fact (n+1) = (n+1) * fact n

main :: IO ()
main = print (f 'c', g (1 :: Int), sorted [fact 3, fact 2, fact 4])

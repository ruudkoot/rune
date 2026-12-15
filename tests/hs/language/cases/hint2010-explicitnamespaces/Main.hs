module Main (main, type (:+:)) where
data a :+: b = L a | R b
main :: IO ()
main = return ()

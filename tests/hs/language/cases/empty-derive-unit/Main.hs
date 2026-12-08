-- `deriving ()` derives nothing, which condition 6 allows
module Main where
data Void deriving ()
data Box a deriving ()
main :: IO ()
main = putStrLn "ok"

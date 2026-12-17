-- Report 2010 11, condition 6: a type with no constructors derives no class, so `deriving ()` (m = 0) is its only
-- deriving form.
module Main (main) where

data Void deriving ()
data Box a deriving ()

main :: IO ()
main = return ()

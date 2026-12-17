-- Report 4.1.1: kind inference checks the validity of type expressions: a class is no synonym's type (4.2.2): type Showish = Show.
module Main (main) where

type Showish = Show

f :: Showish a => a -> a
f x = x

main :: IO ()
main = return ()

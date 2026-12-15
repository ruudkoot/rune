-- Report 4.1.1: kind inference checks the validity of type expressions: a class applied is no constructor's field (4.1.2).
module Main (main) where

class SClass a where
  sFun :: a -> SData a

data SData a = SCon (SClass a)

main :: IO ()
main = return ()

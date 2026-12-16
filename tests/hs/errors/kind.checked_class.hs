-- Report 4.1.1: kind inference checks the validity of type expressions: a class is no type (4.1.2): toXML :: a -> XML.
module Main (main) where

class XML a where
  toXML :: a -> XML

main :: IO ()
main = return ()

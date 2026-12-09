-- rows: N11
-- Report 2010 22.1: Data.Ratio's Show (Ratio a) instance is printed a parenthesis short, which does not parse; rhc
-- reads it as 98's line, showsPrec p (x:%y) = showParen (p > ratPrec) (showsPrec (ratPrec+1) x . showString " % "
-- . showsPrec (ratPrec+1) y) (reading N11, overlay ov.ratio.showparen): parenthesised above precedence 7, each part
-- shown at 8.
module Main (main) where

import Data.Ratio

main :: IO ()
main = do
  print (3 % 4 :: Rational)
  print (Just (1 % 2 :: Rational))
  print ((-1) % 2 :: Rational, [2 % 6 :: Ratio Int])
  print (Just ((-3) % 9 :: Ratio Int))

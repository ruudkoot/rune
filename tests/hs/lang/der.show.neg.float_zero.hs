-- rows: der.show.readable der.read.neg R42 R88
-- Report 10.4, readings.md R88: a negative zero is shown as a negative Float or Double is, parenthesised above
-- precedence 6, where showSigned, which R42 takes, tests x < 0 alone and shows Just -0.0, which is not syntactically
-- correct: in Just, by showsPrec at 6, 7 and 11, in a derived record, whose fields are shown at 0, and at an infix
-- constructor, in a list and a pair, at Double and Float, and read back with its sign. rhc tests x < 0 ||
-- isNegativeZero x, as base 4.3's showSignedFloat does (the owner's word of 2026-12-15). The expected output is GHC
-- 9.4.7's under the 98 shim, and under the 2010 shim the same; Hugs prints Just -0.0 and the terms at 7 and 11 bare,
-- and reads each back as 0.0.
module Main (main) where

data R = R { rd :: Double, rf :: Float } deriving (Show, Read)

data I = Double :*: Float deriving (Show, Read)

nd :: Double
nd = -0.0

nf :: Float
nf = -0.0

signs :: R -> (Bool, Bool)
signs (R a b) = (isNegativeZero a, isNegativeZero b)

isigns :: I -> (Bool, Bool)
isigns (a :*: b) = (isNegativeZero a, isNegativeZero b)

main :: IO ()
main = do
  print (Just nd, Just nf)
  putStrLn (unwords ([showsPrec p nd "" | p <- [6, 7, 11]] ++ [showsPrec p nf "" | p <- [6, 7, 11]]))
  print (R nd nf, nd :*: nf, Just (nd :*: nf))
  print ([nd], [nf], (nd, 1 :: Int), (nf, 1 :: Int))
  print (Just (0 :: Double), R 0 0, 0 :*: 0)
  print (fmap isNegativeZero (read (show (Just nd)) :: Maybe Double), fmap isNegativeZero (read (show (Just nf)) :: Maybe Float))
  print [isNegativeZero (read (showsPrec p nd "") :: Double) | p <- [6, 7, 11]]
  print (signs (read (show (R nd nf))), isigns (read (show (nd :*: nf))), fmap isigns (read (show (Just (nd :*: nf))) :: Maybe I))
  print (map isNegativeZero (read (show [nd]) :: [Double]), map isNegativeZero (read (show [nf]) :: [Float]))
  print (let (a, n) = read (show (nd, 1 :: Int)) :: (Double, Int) in (isNegativeZero a, n),
         let (a, n) = read (show (nf, 1 :: Int)) :: (Float, Int) in (isNegativeZero a, n))

-- TypeOperators across modules: Ops exports its type operators of a
-- constructor's symbol by name in parentheses, and Plus one of a
-- variable's symbol with all its names; their fixities go with them. Main
-- uses them qualified and not, at those fixities, and an instance of a
-- class operator, which needs MultiParamTypeClasses too. GHC 9.4.7 prints
-- the same.
module Main (main) where

import Ops
import qualified Ops as O
import Plus

three :: Int :+: Bool :+: Char
three = R (L True)

four :: Int O.:*: Bool O.:*: Char O.:*: ()
four = P (P (P 4 False) 'f') ()

summed :: Int + Bool + Char
summed = Plus 1 (Plus True 'c')

twice :: Two Int
twice = P 2 2

main :: IO ()
main = do
  print three
  print four
  print summed
  print twice
  print (conv [1, 2 :: Int] :: [Integer])

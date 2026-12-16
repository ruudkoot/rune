{-# LANGUAGE OverloadedStrings #-}
-- GHC's own example (overloaded_strings.rst): a string pattern at a type of
-- the program's, compared by `==`, which its derived Eq gives; a derived
-- instance's literals are String's
module Main where

import Data.String( IsString(..) )

newtype MyString = MyString String deriving (Eq, Show)
instance IsString MyString where
    fromString = MyString

greet :: MyString -> MyString
greet "hello" = "world"
greet other = other

data T = A | B deriving (Show, Read)

-- a binding of no signature: its context (Eq a, IsString a)
isHello "hello" = True
isHello _ = False

main = do
    print $ greet "hello"
    print $ greet "fool"
    print (read "B" :: T)
    print (isHello ("hello" :: MyString), isHello ("hello" :: String), isHello ("fool" :: String))
    case "hi" of
      "hi" -> putStrLn "a String's pattern"
      _ -> putStrLn "not"

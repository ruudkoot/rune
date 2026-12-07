-- rows: R159
-- Report 2.2 (R159, the owner's reading of 2026-11-24): uniWhite is any character of Unicode's White_Space, so next
-- line (U+0085), the line separator (U+2028) and the paragraph separator (U+2029) separate lexemes, here between
-- the lexemes of f, g, h and main. None is a newline: a `+` after one is not at column 1 of a line, where layout
-- would begin a declaration and the module would not parse. Each also closes a string gap, whose white characters
-- are the lexer's.
module Main (main) where

f :: Int -> Int
f x = x+1

g :: Int -> Int
g x = x + 1

h :: Int -> Int
h x = x + 1

s :: String
s = "a\  \b"

main :: IO ()
main = print (f 1, g 2, h 3, s)

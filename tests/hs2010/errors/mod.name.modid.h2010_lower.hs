-- Report 2010 2.4 and 5: modid -> {conid .} conid, each part of a module name a conid, so `Data.list` is no module
-- name (it is the variable `list` qualified by `Data`), and a header that names it is refused.
module Data.list where

x :: Int
x = 1

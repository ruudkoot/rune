-- A constructor declared with fields but none, for Main's `..`.
module A (T (..)) where

data T = C {} | D Int

-- Report 8.3: ccall, cplusplus, dotnet, jvm and stdcall, and safe, unsafe and export, are special only inside a
-- foreign declaration: elsewhere they are ordinary variables, and dynamic and wrapper ordinary entities' words.
module Main (main) where

ccall, cplusplus, dotnet, jvm, stdcall, safe, unsafe, export, dynamic, wrapper :: Int
ccall = 1
cplusplus = 2
dotnet = 3
jvm = 4
stdcall = 5
safe = 6
unsafe = 7
export = 8
dynamic = 9
wrapper = 10

foreign import ccall safe "stdlib.h labs" c_labs :: Int -> Int

main :: IO ()
main = print (c_labs (negate (sum [ccall, cplusplus, dotnet, jvm, stdcall, safe, unsafe, export, dynamic, wrapper])))

-- Module System.IO.Error, chapter 42 of the Haskell 2010 Report, which
-- prints no code for it: rhc's library of Haskell 98's IO, the names 2010
-- gives this module, as provenance.tsv says. A modified version of the
-- Report and of 98's code, which does not define Haskell 2010: LICENSE says
-- what was changed. mkIOError, annotateIOError, IOErrorType and its eight
-- values are M14's.

module System.IO.Error (
    IOError, userError,
    isAlreadyExistsError, isDoesNotExistError, isAlreadyInUseError,
    isFullError, isEOFError, isIllegalOperation, isPermissionError,
    isUserError,
    ioeGetErrorString, ioeGetHandle, ioeGetFileName,
    ioError, catch, try
    ) where

import PreludeRuntime                      -- Handle, IOError's details (rhc's)

isAlreadyExistsError  :: IOError -> Bool
isAlreadyExistsError e =  ioErrorKind e == AlreadyExists
isDoesNotExistError   :: IOError -> Bool
isDoesNotExistError e =  ioErrorKind e == DoesNotExist
isAlreadyInUseError   :: IOError -> Bool
isAlreadyInUseError e =  ioErrorKind e == AlreadyInUse
isFullError           :: IOError -> Bool
isFullError e         =  ioErrorKind e == Full
isEOFError            :: IOError -> Bool
isEOFError e          =  ioErrorKind e == EOF
isIllegalOperation    :: IOError -> Bool
isIllegalOperation e  =  ioErrorKind e == IllegalOperation
isPermissionError     :: IOError -> Bool
isPermissionError e   =  ioErrorKind e == Permission
isUserError           :: IOError -> Bool
isUserError e         =  ioErrorKind e == User

ioeGetErrorString     :: IOError -> String
ioeGetErrorString e   =  ioErrorText e
ioeGetHandle          :: IOError -> Maybe Handle
ioeGetHandle          =  ioErrorHandle
ioeGetFileName        :: IOError -> Maybe FilePath
ioeGetFileName        =  ioErrorFile

try            :: IO a -> IO (Either IOError a)
try f          =  catch (do r <- f
                            return (Right r))
                        (return . Left)

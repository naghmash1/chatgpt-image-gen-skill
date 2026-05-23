@echo off
REM Windows shim for imgnobg. Invokes the Python script that lives next to this file.
REM Requires the Python launcher `py` (bundled with python.org installers) OR `python` on PATH.
where py >nul 2>nul
if %ERRORLEVEL%==0 (
    py -3 "%~dp0imgnobg" %*
) else (
    python "%~dp0imgnobg" %*
)

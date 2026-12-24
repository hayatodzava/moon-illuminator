@echo off
setlocal EnableExtensions
rem ASCII-only batch wrapper: locate MSVC with vswhere and run host logic tests.
set "TESTS=%~dp0"
set "ROOT=%TESTS%.."
set "OUT=%ROOT%\..\..\.tools\build_host"

set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if not exist "%VSWHERE%" (
  echo ERROR: vswhere.exe not found. Install Visual Studio Build Tools with C++ workload.
  exit /b 1
)
set "VSDIR="
for /f "usebackq tokens=*" %%i in (`"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VSDIR=%%i"
if not defined VSDIR (
  echo ERROR: no Visual Studio installation with C++ tools.
  exit /b 1
)
call "%VSDIR%\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 exit /b 1
if not exist "%OUT%" mkdir "%OUT%"

for %%N in (schedule_engine_test wifi_policy_test effects_test) do (
  echo === %%N ===
  cl /nologo /EHsc /W4 /utf-8 /std:c++17 /I"%ROOT%" "%TESTS%%%N.cpp" /Fe:"%OUT%\%%N.exe" /Fo:"%OUT%\%%N.obj"
  if errorlevel 1 goto :fail
  "%OUT%\%%N.exe"
  if errorlevel 1 goto :fail
)
echo ALL HOST TESTS PASSED
exit /b 0
:fail
echo HOST TESTS FAILED
exit /b 1
endlocal

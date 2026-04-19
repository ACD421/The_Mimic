@echo off
REM The Mimic — Build Script
REM 2026
REM
REM This script packages The Mimic for deployment.
REM
REM Requirements:
REM   - Python 3.10+ (implant + server + operator)
REM   - Flask (pip install flask) — server only
REM   - MSVC Build Tools (optional, for C++ Windows implant)
REM   - Android SDK + NDK (optional, for Android native build)
REM
REM Usage:
REM   build.bat                 — Package everything into The_Mimic.zip
REM   build.bat server          — Start the C2 server
REM   build.bat operator        — Start the operator console
REM   build.bat cpp             — Compile C++ Windows implant
REM   build.bat check           — Verify all files and dependencies

echo.
echo  ========================================
echo   THE MIMIC — Build System
echo   2026
echo  ========================================
echo.

if "%1"=="server" goto server
if "%1"=="operator" goto operator
if "%1"=="cpp" goto cpp
if "%1"=="check" goto check
goto package

:server
echo [*] Starting Unified C2 Server...
python infrastructure\mimic_unified_server.py --port 8443 --debug
goto end

:operator
echo [*] Starting Operator Console...
if exist mimic_loot.db (
    python infrastructure\mimic_unified_operator.py --local mimic_loot.db
) else (
    echo [!] No local database found. Use --server to connect to remote C2.
    python infrastructure\mimic_unified_operator.py %2 %3
)
goto end

:cpp
echo [*] Compiling C++ Windows Implant...
cd cpp
if exist "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" (
    call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
)
if exist "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" (
    call "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
)
call build.bat
cd ..
goto end

:check
echo [*] Checking file integrity...
echo.

REM Windows modules
set MISSING=0
for %%f in (
    windows\mimic_profiler.py
    windows\mimic_parasite.py
    windows\mimic_c2_shaper.py
    windows\mimic_ghost_storage.py
    windows\mimic_orchestrator.py
    windows\mimic_brain.py
    windows\mimic_server.py
    windows\mimic_operator.py
    windows\dropper_v2.py
) do (
    if exist %%f (
        echo   [OK] %%f
    ) else (
        echo   [!!] MISSING: %%f
        set MISSING=1
    )
)

REM C++ modules
for %%f in (
    cpp\mimic.h
    cpp\mimic_main.cpp
    cpp\mimic_brain.cpp
    cpp\mimic_c2.cpp
    cpp\mimic_ghost.cpp
    cpp\mimic_parasite.cpp
    cpp\mimic_profiler.cpp
    cpp\mimic_rootkit.cpp
    cpp\mimic_rootkit_v2.cpp
    cpp\mimic_syscalls.h
    cpp\mimic_syscalls_v2.h
    cpp\build.bat
) do (
    if exist %%f (
        echo   [OK] %%f
    ) else (
        echo   [!!] MISSING: %%f
        set MISSING=1
    )
)

REM Mobile core
for %%f in (
    mobile_core\mimic_mobile_core.py
    mobile_core\mimic_mobile_c2.py
    mobile_core\mimic_mobile_gps.py
    mobile_core\mimic_mobile_harvest.py
    mobile_core\mimic_mobile_brain.py
) do (
    if exist %%f (
        echo   [OK] %%f
    ) else (
        echo   [!!] MISSING: %%f
        set MISSING=1
    )
)

REM Android modules
for %%f in (
    android\mimic_android_a11y.py
    android\mimic_android_persist.py
    android\mimic_android_orchestrator.py
) do (
    if exist %%f (
        echo   [OK] %%f
    ) else (
        echo   [!!] MISSING: %%f
        set MISSING=1
    )
)

REM iOS modules
for %%f in (
    ios\mimic_ios_implant.js
    ios\mimic_ios_persist.py
) do (
    if exist %%f (
        echo   [OK] %%f
    ) else (
        echo   [!!] MISSING: %%f
        set MISSING=1
    )
)

REM Infrastructure
for %%f in (
    infrastructure\mimic_unified_server.py
    infrastructure\mimic_unified_operator.py
) do (
    if exist %%f (
        echo   [OK] %%f
    ) else (
        echo   [!!] MISSING: %%f
        set MISSING=1
    )
)

REM Docs
for %%f in (
    README.md
    build.bat
) do (
    if exist %%f (
        echo   [OK] %%f
    ) else (
        echo   [!!] MISSING: %%f
        set MISSING=1
    )
)

echo.
if %MISSING%==0 (
    echo  [+] All files present. Framework integrity verified.
) else (
    echo  [!] Missing files detected. Check above.
)
echo.

REM Check Python
python --version >nul 2>&1
if %ERRORLEVEL%==0 (
    echo   [OK] Python found
) else (
    echo   [!!] Python not found in PATH
)

REM Check Flask
python -c "import flask" >nul 2>&1
if %ERRORLEVEL%==0 (
    echo   [OK] Flask installed
) else (
    echo   [!!] Flask not installed (pip install flask)
)

goto end

:package
echo [*] Packaging The Mimic...

REM Create zip
python _package.py

goto end

:end
echo.
echo Done.
